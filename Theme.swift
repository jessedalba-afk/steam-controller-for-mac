import SwiftUI
private extension Color {
    init(rgb:Int) {
        self.init(red:Double(rgb >> 16)/255,green:Double((rgb >> 8)&255)/255,blue:Double(rgb&255)/255)
    }
}
enum KeyTheme:String, CaseIterable {
    case console = "Console", frost = "Frost", midnight = "Nebula", retro = "Arcade"
    case ocean = "Lagoon", orchid = "Orchid", contrast = "Contrast", paper = "Paper", pine = "Forest", terminal = "Terminal"
    case transparent = "Transparent", oledGlass = "OLED Glass"
    // Preserve the original preference IDs across palette changes.
    var displayName:String { self == .pine ? "Slate":rawValue }

    // Panel, key, focus, lettering, corner radius
    private var palette:(Int,Int,Int,Int,Double) {
        switch self {
        case .console:return (0x18181a,0x38383b,0xfafafa,0xfafafa,8)
        case .frost:return (0xd7e3f0,0xffffff,0x1246ad,0x132244,12)
        case .midnight:return (0x191438,0x3b3166,0xcfa7ff,0xf7f4ff,22)
        case .retro:return (0x201710,0x493629,0xffb242,0xffe7bd,3)
        case .ocean:return (0x10192b,0x233959,0x9ac3ff,0xf2f6ff,15)
        case .orchid:return (0x301026,0x612547,0xff90cb,0xffedf7,26)
        case .contrast:return (0x000000,0x171717,0xffeb12,0xffffff,3)
        case .paper:return (0xf3e7cb,0xfff9eb,0x8a321b,0x382712,6)
        case .pine:return (0x262932,0x474e5d,0xd8e0f5,0xf3f5fa,12)
        case .terminal:return (0x0e0d0c,0x292522,0xffdaa1,0xffebc9,2)
        case .transparent:return (0xeaf3ff,0xffffff,0x0551bd,0x081830,16)
        case .oledGlass:return (0x020408,0x000000,0xe9ebef,0xf7faff,11)
        }
    }
    var panel:Color {Color(rgb:palette.0)}
    var key:Color {
        let face=Color(rgb:palette.1)
        switch self {
        case .transparent:return face.opacity(0.63)
        case .oledGlass:return face.opacity(0.77)
        default:return face
        }
    }
    var highlight:Color {Color(rgb:palette.2)}
    var ink:Color {Color(rgb:palette.3)}
    var radius:Double {palette.4}
    var light:Bool {self == .frost || self == .paper || self == .transparent}
    var isGlass:Bool {self == .transparent || self == .oledGlass}
    var font:Font.Design {
        switch self {
        case .retro,.terminal:return .monospaced
        case .paper:return .serif
        case .console,.contrast,.oledGlass:return .default
        default:return .rounded
        }
    }
    var gradient:LinearGradient {
        let top:Color
        switch self {
        case .midnight:top=Color(rgb:0x40225b)
        case .orchid:top=Color(rgb:0x511937)
        case .transparent:top=Color(rgb:0xb7e7fc)
        case .oledGlass:top=Color(rgb:0x24252a)
        default:top=panel
        }
        return LinearGradient(colors:[top,panel],startPoint:.topLeading,endPoint:.bottomTrailing)
    }
}
enum Layout:String,CaseIterable {
    case standard = "Standard", split = "Split", code = "Code"
}
