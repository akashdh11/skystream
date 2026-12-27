#!/bin/bash
# Signs @USER@ in automatically (root): backs up GDM's config once, adds auto-login, restarts GDM. gdm-restore.sh
# puts the config back before the VM stops.
set -eu
C=/etc/gdm3/custom.conf
[ -f $C.skybak ] || cp -p $C $C.skybak
python3 - << 'PY'
p = '/etc/gdm3/custom.conf'
s = open(p).read()
if 'AutomaticLogin=@USER@' not in s:
    s = s.replace('[daemon]\n', '[daemon]\nAutomaticLoginEnable=true\nAutomaticLogin=@USER@\n', 1)
    open(p, 'w').write(s)
PY
systemctl restart gdm3
echo autologin-on
