#!/bin/sh
set -eu
if [ "$(id -u)" -ne 0 ]; then echo "Run with administrator privileges.";exit 1;fi
for name in home driver;do
    job="local.dalba.steamcontroller.$name"
    /bin/launchctl bootout "system/$job" 2>/dev/null || true
    /bin/rm -f "/Library/LaunchDaemons/$job.plist"
done
/bin/rm -f /Library/PrivilegedHelperTools/local.dalba.steamcontroller.home
/usr/sbin/pkgutil --forget local.dalba.steamcontroller.bridge
