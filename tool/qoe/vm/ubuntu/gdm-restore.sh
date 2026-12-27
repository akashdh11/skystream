#!/bin/bash
# Puts GDM's config back as it was (root), and prints how many auto-login lines remain: 0.
set -eu
C=/etc/gdm3/custom.conf
[ -f $C.skybak ] && mv -f $C.skybak $C
grep -c "AutomaticLogin=@USER@" $C || true
