// Restricted keyboard bridge for the installed Steam Controller for Mac build.
// Only the local console user and the pinned client may request these actions.
#include <Security/Security.h>
#include <launch.h>
#include <unistd.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <atomic>
#include <chrono>
#include <thread>
#include <pqrs/karabiner/driverkit/virtual_hid_device_driver.hpp>
#include <pqrs/karabiner/driverkit/virtual_hid_device_service.hpp>
#include <pqrs/osx/autorelease_pool.hpp>

using namespace std::chrono_literals;
namespace service = pqrs::karabiner::driverkit::virtual_hid_device_service;
namespace report = pqrs::karabiner::driverkit::virtual_hid_device_driver::hid_report;

static bool authorized(int fd, SecRequirementRef requirement) {
    uid_t uid; gid_t gid;
    struct stat console{};
    if (getpeereid(fd,&uid,&gid) || uid != CLIENT_UID ||
        stat("/dev/console",&console) || console.st_uid != uid) return false;
    audit_token_t token{};
    socklen_t size=sizeof(token);
    if (getsockopt(fd,SOL_LOCAL,LOCAL_PEERTOKEN,&token,&size) || size!=sizeof(token)) return false;
    auto data=CFDataCreate(nullptr,reinterpret_cast<const UInt8*>(&token),size);
    if (!data) return false;
    const void *key=kSecGuestAttributeAudit, *value=data;
    auto attrs=CFDictionaryCreate(nullptr,&key,&value,1,&kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
    SecCodeRef code=nullptr;
    bool valid=attrs && SecCodeCopyGuestWithAttributes(nullptr,attrs,kSecCSDefaultFlags,&code)==errSecSuccess &&
        SecCodeCheckValidity(code,kSecCSDefaultFlags,requirement)==errSecSuccess;
    if (code) CFRelease(code);
    if (attrs) CFRelease(attrs);
    CFRelease(data);
    return valid;
}

static std::atomic<bool> keyboard(false), mouse(false);
static bool reply(int fd,char value) {return write(fd,&value,1)==1;}
static bool exchange(int fd,char question,char answer) {
    char c=0;
    return reply(fd,question) && read(fd,&c,1)==1 && c==answer;
}
static uint8_t buttons=0;
static auto lastPointer=std::chrono::steady_clock::now();
static void release(service::client& device) {
    if (buttons) device.async_post_report(report::pointing_input{});
    buttons=0;
}
static void handle(int fd,service::client& device) {
    char command=0;
    if (read(fd,&command,1)!=1) return;
    if (!keyboard || !mouse) {reply(fd,'D');return;}
    if (command=='?') {reply(fd,'R');return;}
    // Only relative motion with two button bits. Never accept absolute targets.
    if (command=='M') {
        uint8_t frame[3]{};
        if (recv(fd,frame,3,MSG_WAITALL)!=3 || frame[2]>3) return;
        report::pointing_input move;
        move.x=frame[0];move.y=frame[1];
        buttons=frame[2];
        if (buttons & 1) move.buttons.insert(1);
        if (buttons & 2) move.buttons.insert(2);
        lastPointer=std::chrono::steady_clock::now();
        device.async_post_report(move);
        reply(fd,'S');
        return;
    }
    // A wheel packet encodes one axis and at most six ticks.
    auto packet=static_cast<unsigned char>(command);
    if ((packet & 0xe0)==0x80) {
        int amount=packet & 7;
        if (amount==0 || amount>6) return;
        if (buttons) return;
        report::pointing_input scroll;
        auto& axis=(packet & 16) ? scroll.horizontal_wheel:scroll.vertical_wheel;
        axis=static_cast<uint8_t>((packet & 8) ? -amount:amount);
        device.async_post_report(scroll);
        reply(fd,'S');
        return;
    }
    const bool history = command=='B' || command=='F';
    // Fixed shortcuts only. No caller-provided HID usages, key chords or strings.
    switch (command) {
        case 'B': case 'F': case 'H': case 'C': case 'P': case 'V': case 'G':
        case 'X': case 'W': case 'U': case 'l': case 'r': case 'u': case 'd':
        case 't': case 's': case 'e': case 'n': case 'D': case 'O': case 'J': case 'K':break;
        default:return;
    }
    release(device);
    // The user process rechecks the pointer at delivery, and waits for
    // keyboard focus to move before authorizing any keystroke.
    if (!reply(fd,'R')) return;
    char mode=0;
    if (read(fd,&mode,1)!=1) return;
    if (mode=='F') {
        report::pointing_input focus;
        focus.buttons.insert(4);
        device.async_post_report(focus);
        std::this_thread::sleep_for(22ms);
        device.async_post_report(report::pointing_input{});
    } else if (mode!='K') return;
    if (!exchange(fd,'K','Y') || !keyboard) return;
    if (command=='H' || command=='U' || command=='G' || command=='K' || command=='D') {
        report::apple_vendor_top_case_input globe;
        globe.keys.insert(type_safe::get(pqrs::hid::usage::apple_vendor_top_case::keyboard_fn));
        device.async_post_report(globe);
        std::this_thread::sleep_for(18ms);
    }
    report::keyboard_input key;
    using namespace pqrs::hid::usage::keyboard_or_keypad;
    if (command=='C' || command=='W' || command=='O' || command=='J' || history) key.modifiers.insert(report::modifier::left_command);
    if (command=='s') key.modifiers.insert(report::modifier::left_shift);
    const auto usage = command=='l' ? keyboard_left_arrow
                               : command=='r' ? keyboard_right_arrow
                               : command=='u' ? keyboard_up_arrow
                               : (command=='d' || command=='J') ? keyboard_down_arrow
                               : command=='O' ? keyboard_o
                               : command=='K' ? keyboard_c
                               : command=='D' ? keyboard_d
                               : command=='e' ? keyboard_escape
                               : command=='n' ? keyboard_return_or_enter
                               : (command=='s' || command=='t') ? keyboard_tab
                               : history ? (command=='B' ? keyboard_open_bracket : keyboard_close_bracket)
                               : command=='P' ? keyboard_spacebar
                               : (command=='V' || command=='G') ? keyboard_f
                               : command=='X' ? keyboard_delete_or_backspace
                               : command=='W' ? keyboard_w
                               : command=='U' ? keyboard_up_arrow : keyboard_h;
    key.keys.insert(type_safe::get(usage));
    device.async_post_report(key);
    std::this_thread::sleep_for(30ms);
    device.async_post_report(report::keyboard_input{});
    if (command=='H' || command=='U' || command=='G' || command=='K' || command=='D') {
        std::this_thread::sleep_for(16ms);
        device.async_post_report(report::apple_vendor_top_case_input{});
    }
    reply(fd,'S');
}

int main() {
    SecRequirementRef req=nullptr;
    if (SecRequirementCreateWithString(CFSTR("cdhash H\"" CLIENT_HASH "\""),kSecCSDefaultFlags,&req)!=0) return 2;
    int *sockets=nullptr;
    size_t count=0;
    if (launch_activate_socket("Control",&sockets,&count)!=0 || count!=1) return 3;
    if (fcntl(sockets[0],F_SETFL,0)<0) return 4;
    signal(SIGPIPE,SIG_IGN);
    pqrs::dispatcher::extra::initialize_shared_dispatcher(pqrs::osx::autorelease_pool::execute_with_autorelease_pool);
    {
        service::client client;
        auto connection=client.connect({
            .connected=[&]{
                service::virtual_hid_keyboard_parameters params(pqrs::hid::vendor_id::value_t(0x05ac),
                  pqrs::hid::product_id::value_t(0x024f),pqrs::hid::country_code::not_supported);
                client.async_virtual_hid_keyboard_initialize(params);
                client.async_virtual_hid_pointing_initialize();
            },
            .closed=[]{keyboard=false;mouse=false;},
            .virtual_hid_keyboard_ready=[](bool b){keyboard=b;},
            .virtual_hid_pointing_ready=[](bool b){mouse=b;}
        });
        client.async_start();
        for (;;) {
            if (buttons && std::chrono::steady_clock::now()-lastPointer>260ms) release(client);
            pollfd listener{sockets[0],POLLIN,0};
            if (poll(&listener,1,buttons?60:-1)<=0) continue;
            int fd=accept(sockets[0],nullptr,nullptr);
            if (fd<0) {if (errno==EINTR) continue;break;}
            timeval wait{0,750000};
            setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&wait,sizeof(wait));
            setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&wait,sizeof(wait));
            if (authorized(fd,req)) handle(fd,client);
            close(fd);
        }
    }
    pqrs::dispatcher::extra::terminate_shared_dispatcher();
    CFRelease(req);
    return 1;
}
