#!/bin/sh
# ruby: kscreenlocker_greet renders a pure-black greeter on MT6877/panfrost
# in the GPU path (status bar remains visible because it is a separate panel
# window). The lockscreen is static; run the real greeter with Qt Quick
# software rendering instead.
export QT_QUICK_BACKEND=software
exec "$0.real" "$@"
