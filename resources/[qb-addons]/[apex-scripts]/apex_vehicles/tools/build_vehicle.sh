#!/usr/bin/env bash
cd "$(dirname "$0")"

# APEX_SIBLING_GUARD: running this straight out of an sftp client's temporary
# folder copies only this file, so build_vehicle.js is not beside it. Say so plainly
# instead of letting node print a stack trace.
if [ ! -f "build_vehicle.js" ]; then
    echo "  [STOP] build_vehicle.js is not next to this script."
    echo "  It ran from: $(pwd)"
    echo
    echo "  This usually means the script was opened from inside an FTP/SFTP"
    echo "  client, which downloads only the file you clicked."
    echo "  Download the whole apex_vehicles folder, then run tools/build_vehicle.sh from it."
    exit 1
fi
echo "Apex Vehicle Studio - building plug-and-play vehicle(s)..."
node build_vehicle.js
