# vm_lib.sh: what windows-round.sh and ubuntu-round.sh share on the Mac (sourced, never run). P1 Part 5 research A,
# 3.16: the rules that cost hours when they were broken are written in here.
#
# Knobs (environment): QOE_VM_POLL (seconds between looks, 15), QOE_VM_RETRY (seconds before a command prlctl failed to
# send goes again, 1), and in whole seconds QOE_VM_BOOT_LIMIT (for the VM and the user's session to answer, 600),
# QOE_VM_SETUP_LIMIT (the guest's setup, 3600), QOE_VM_STEP_LIMIT (one step, 5400), QOE_VM_LIMIT (every step together,
# 28800); QOE_SERVER_PYTHON (the servers' python3).

VM_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$VM_HERE/../qoe_lib.sh"
export QOE_NOISY QOE_FRESH QOE_TORRENT QOE_STARTS QOE_TRIGGERS_VM

# The Mac's side of the Parallels network: the only address a round's servers bind. There is no setting for another.
VM_BIND=10.211.55.2
VM_POLL=${QOE_VM_POLL:-15} VM_RETRY=${QOE_VM_RETRY:-1}
VM_SERVERS='' VM_WATCH=''

# The round's four ports on VM_BIND: its file server's, the two scenario servers' and the first one's TLS 1.3 port. Each
# VM has four of its own, so a round on each can run at once: Ubuntu's are these, windows-round.sh sets Windows'. The
# guest's steps are told them too (vm_steps.py reads QOE_VM_PORTS).
vm_ports() { # FILES SERVER SERVER2 TLS
  VM_FILES=$1 VM_PORT=$2 VM_PORT2=$3 VM_TLS=$4
  export QOE_VM_PORTS="$*"
}
vm_ports 8765 18081 18082 18443

# VM's start, with its window on the Mac's screen: the owner watches the rounds. prlctl alone starts a VM that nobody sees;
# with Parallels open it has its window. -g leaves the window in front that is in front.
vm_start() { # VM
  open -ga 'Parallels Desktop' < /dev/null > /dev/null 2>&1
  prlctl start "$1" < /dev/null > /dev/null 2>&1
}

vm_say() { # LOG TEXT
  echo "$(date +%H:%M:%S) $2" | tee -a "$1"
}

# The test tree as the VM gets it: this tree without builds, caches, the media, docs, git or the root's defines file.
# A dart-defines.json anywhere in the tarball stops the round before anything starts: a define is compiled into the
# app, and a VM's test tree outlives the round until the cleanup.
vm_tarball() { # ROOT OUT
  local root=$1 out=$2 parent base
  parent=$(dirname "$root") base=$(basename "$root")
  COPYFILE_DISABLE=1 tar --no-mac-metadata --no-xattrs -s ",^$base,skystream," -czf "$out" -C "$parent" \
    --exclude="$base/build" --exclude='*/build/*' --exclude='*/.dart_tool' --exclude='*/.gradle' --exclude='*/Pods' \
    --exclude='*/.cxx' --exclude='*/.kotlin' --exclude='*/ephemeral' --exclude="$base/dart-defines.json" \
    --exclude="$base/.superpowers" --exclude="$base/docs" --exclude='*/.DS_Store' --exclude="$base/.idea" \
    --exclude="$base/.git" --exclude="$base/tool/qoe/media" "$base" || return 1
  if [ "$(tar -tzf "$out" | grep -c 'dart-defines\.json')" != 0 ]; then
    echo 'ABORT: a dart-defines.json is in the tarball; nothing was started' >&2
    rm -f "$out"
    return 1
  fi
  echo "tarball $(du -h "$out" | cut -f1), sha256 $(shasum -a 256 "$out" | cut -c1-16)"
}

# The guest scripts for the round, from vm_steps.py and the templates beside this file.
vm_guest() { # KIND OUT KEY=VALUE...: KIND windows-run SET, ubuntu-run SET, or render TEMPLATE lf|crlf
  python3 -I -B "$VM_HERE/vm_steps.py" "$@"
}

# Whether the round serves the fetched set to a coreloop step and tells the core loop where it is (vm_steps.py; Task
# 2K-16, Ruling 2K-21): QOE_COMPAT_SET=1, exported, when ROOT/build/compat/fetched.json exists, which a fetch writes
# last; unset otherwise, whatever the environment held, so the files the round serves and the guest's run agree. It
# reads nothing of the set: CompatSet.read does, on the guest. A round calls it before it asks vm_steps.py anything.
vm_compat_set() { # ROOT
  if [ -f "$1/build/compat/fetched.json" ]; then
    export QOE_COMPAT_SET=1
  else
    unset QOE_COMPAT_SET
  fi
}

# What SET's steps need served besides the guest's files (vm_steps.py served), into SERVEDIR, where the round's file
# server gives them out and the cleanup deletes them, each by its name: SkyStream's own test fixture, which the
# cloudstream, coreloop and compat steps' suites fetch from the Mac (plan 2F-12, Ruling 2F-80), and the fetched set,
# build/compat, a folder copied whole, so served as compat/, for the compat step, and for a coreloop step when
# vm_compat_set found the set (Ruling 2K-21). So they start and stop with the round's other servers. A path the tree
# lacks stops the round before anything starts, and so does a build/compat with no fetched.json, which a fetch writes
# last: one that stopped leaves a set in part.
vm_serve_files() { # ROOT SERVEDIR SET
  local files f
  files=$(vm_guest served "$3") || return 1
  for f in $files; do
    if [ "$f" = build/compat ] && [ ! -f "$1/$f/fetched.json" ]; then
      echo "the round serves the fetched set, and this tree has no build/compat/fetched.json: fetch it first with" \
        "dart run tool/compat/fetch.dart fetch; no round" >&2
      return 1
    fi
    if [ ! -e "$1/$f" ]; then
      echo "the round serves $f, which this tree lacks: no round" >&2
      return 1
    fi
    cp -R "$1/$f" "$2/" || return 1
  done
}

# Whether VALUE, the round's KNOB, is a test identity's name, checked on the Mac before anything starts (Ruling 2K-42,
# I1): it matches PATTERN, an extended regex, and FILE, the tree's file the setup rewrites (below ROOT), never holds it,
# so the run's guard can find it there only after the rewrite. The clears and the cleanup delete folders named by it,
# so a refusal says which value it refused and why, on stderr, and a FILE the tree lacks refuses too.
vm_test_name() { # VALUE PATTERN KNOB [ROOT FILE]
  local LC_ALL=C
  if ! [[ $1 =~ $2 ]]; then
    echo "$3=$1 is no test identity's name: it must match $2; nothing was started" >&2
    return 1
  fi
  [ $# -ge 5 ] || return 0
  if [ ! -f "$4/$5" ]; then
    echo "$3 is checked against the tree's $5, which this tree lacks; nothing was started" >&2
    return 1
  fi
  if LC_ALL=C grep -qF -- "$1" "$4/$5"; then
    echo "$3=$1 is already in the tree's $5, so the run's guard could pass without the setup's rewrite; nothing" \
      "was started" >&2
    return 1
  fi
}

# What each of the run's clears of the identity's support folder came to (vm_steps.py; Rulings 2K-21, M1, and 2K-42,
# m2): its clears.txt as COMMAND prints it from the guest, read again while it holds fewer lines than WANT, SET's clears
# (vm_steps.py clears), three reads at most, as vm_read_log reads a log again: one read gave nothing back before. Each
# line is said in LOG, "before STEP: gone" as "clear before STEP: gone" and "before STEP: left" as "the clear before
# STEP left its folder", and a read still short as "clears.txt: N of WANT lines read". The run went on after each
# clear, as it would have.
vm_clears() { # LOG WANT COMMAND...
  local log=$1 want=$2 text='' n=0 try line
  shift 2
  for try in 1 2 3; do
    text=$("$@" 2> /dev/null | LC_ALL=C tr -d '\r')
    n=$(printf '%s\n' "$text" | LC_ALL=C grep -c .)
    [ "$n" -lt "$want" ] || break
    [ "$try" = 3 ] || sleep "$VM_POLL"
  done
  while IFS= read -r line; do
    case $line in
      'before '*': left') vm_say "$log" "the clear ${line%: left} left its folder" ;;
      ?*) vm_say "$log" "clear $line" ;;
    esac
  done <<< "$text"
  [ "$n" -ge "$want" ] || vm_say "$log" "clears.txt: $n of $want lines read"
}

# Whether something listens on PORT where a round's server has to: on VM_BIND or on every address. What listens on the
# Mac's loopback alone, such as another run's server for a simulator, isn't in the way.
vm_taken() { # PORT
  lsof -nP -iTCP:"$1" -sTCP:LISTEN -Fn 2> /dev/null | grep -qxE "n(\*|${VM_BIND//./\\.}):$1"
}

# The round's servers, on the VM network only and on the round's ports (vm_ports): the guest's files, and the two
# scenario servers, which drive the VM's triggers (QOE_PRL_VM), the first with the tls13-only row's TLS 1.3 port (P2
# Part 1); the Mac's load beside them. The round's test CA is made fresh into build/qoe/NAME-tls, which the cleanup
# deletes, and only its certificate is served to the guest (qoe-ca.pem): the keys stay on the Mac.
vm_serve() { # ROOT SERVEDIR NAME VM
  local root=$1 dir=$2 name=$3 vm=$4 p py=${QOE_SERVER_PYTHON:-python3}
  local tls=$root/build/qoe/$name-tls
  if ! ifconfig | grep -q "inet $VM_BIND "; then
    echo "this Mac has no $VM_BIND (the Parallels network): no round" >&2
    return 1
  fi
  for p in "$VM_FILES" "$VM_PORT" "$VM_PORT2" "$VM_TLS"; do
    if vm_taken "$p"; then
      echo "port $p is taken: stop what serves it first" >&2
      return 1
    fi
  done
  rm -rf "$tls"
  bash "$root/tool/qoe/mkca.sh" "$tls" vm > /dev/null || return 1
  cp "$tls/ca.pem" "$dir/qoe-ca.pem"
  (cd "$dir" && exec "$py" -m http.server "$VM_FILES" --bind "$VM_BIND" > /dev/null 2>&1) &
  VM_SERVERS=$!
  QOE_PRL_VM=$vm "$py" "$root/tool/qoe/server.py" "$root/tool/qoe/media" "$VM_PORT" --bind "$VM_BIND" \
    --tls-port "$VM_TLS" --tls-cert "$tls/leaf.pem" --tls-key "$tls/leaf.key" \
    --log "$root/build/qoe/$name-server.csv" > /dev/null 2>&1 &
  VM_SERVERS="$VM_SERVERS $!"
  QOE_PRL_VM=$vm "$py" "$root/tool/qoe/server.py" "$root/tool/qoe/media" "$VM_PORT2" --bind "$VM_BIND" \
    --log "$root/build/qoe/$name-server2.csv" > /dev/null 2>&1 &
  VM_SERVERS="$VM_SERVERS $!"
  # The VM is the round's own work, as an emulator's qemu is: counted as other work, Parallels' VM process left 43 of
  # the P1 Part 5 Windows round's rows out of its report. So are Parallels' services; another VM is other work.
  QOE_HOST_OWN="prl_vm_app --vm-name $vm( |\$)|prl_(disp_service|naptd|client_app)|prlctl" \
    bash "$root/tool/qoe/hostwatch.sh" watch "$root/build/qoe/$name-host.csv" &
  VM_WATCH=$!
  # Stopped by their pids: no job notice when they go.
  disown -a
}

# A command in the VM through prlctl exec, with nothing on its stdin, sent again while prlctl itself fails to send it:
# status 255, with "PrlJob_GetRetCode: Invalid argument" (or GetResult) on stderr. With Parallels 27.1 on a busy Mac
# that was one call in five (2026-12-21: 64 of 304 on Ubuntu, 14 of 80 on Windows, each failing at once), and none of
# those had reached the guest, so no command runs twice. A 255 that took ten seconds is no failed send but a command cut
# off midway, a round's setup perhaps, which goes on in the guest: it is not sent again. Ten tries at most. The guest's
# output, its order and its status come through as they are, so a guest command must not end with 255 itself: none a
# round sends does.
vm_exec() { # VM CMD...
  vm_exec_in '' "$@"
}

# The same with TEXT on the command's stdin, given to each try afresh. printf is a shell builtin, so TEXT is in no
# process's arguments.
vm_exec_in() { # TEXT VM CMD...
  local text=$1 vm=$2 rc=0 try began
  shift 2
  for try in 1 2 3 4 5 6 7 8 9 10; do
    began=$SECONDS
    printf '%s' "$text" | prlctl exec "$vm" "$@"
    rc=${PIPESTATUS[1]}
    { [ "$rc" = 255 ] && [ $((SECONDS - began)) -lt 10 ]; } || break
    [ "$try" = 10 ] || sleep "$VM_RETRY"
  done
  return "$rc"
}

# Until CMD succeeds, a look every QOE_VM_POLL s, for at most LIMIT s (whole seconds); status 1 when it never did.
vm_wait() { # LIMIT CMD...
  local limit=$1 start
  shift
  start=$(date +%s)
  until "$@" > /dev/null 2>&1; do
    if [ $(($(date +%s) - start)) -ge "$limit" ]; then
      return 1
    fi
    sleep "$VM_POLL"
  done
}

vm_stop_servers() {
  local pid
  for pid in $VM_SERVERS $VM_WATCH; do
    kill "$pid" 2> /dev/null || true
  done
  VM_SERVERS='' VM_WATCH=''
}

# On how many of the round's ports something still listens (vm_taken), said in LOG: 0 once its servers are stopped.
vm_listening() { # LOG
  local p n=0
  for p in "$VM_FILES" "$VM_PORT" "$VM_PORT2" "$VM_TLS"; do
    if vm_taken "$p"; then n=$((n + 1)); fi
  done
  vm_say "$1" "listening on $VM_FILES/$VM_PORT/$VM_PORT2/$VM_TLS: $n"
}

# Whatever a trigger left set on the VM: paused, unplugged or behind a 100 % loss. The network settings outlive the
# VM's stop, so they are undone before it. Parallels 27.0.2's prlctl parses --network-conditioner; the
# --network-condition its help gives is refused.
# Only on a VM that runs or is paused, and each order for QOE_VM_UNDO_LIMIT s at most: on a machine that hung in its
# stop, "set" never came back, and the round stood behind it with the VMs' place (2026-12-29).
vm_undo_triggers() { # VM
  local limit=${QOE_VM_UNDO_LIMIT:-20}
  case $(timeout "$limit" prlctl status "$1" < /dev/null 2> /dev/null) in
    *' running' | *' paused') ;;
    *) return 0 ;;
  esac
  timeout "$limit" prlctl resume "$1" < /dev/null > /dev/null 2>&1 || true
  timeout "$limit" prlctl set "$1" --device-connect net0 < /dev/null > /dev/null 2>&1 || true
  timeout "$limit" prlctl set "$1" --network-conditioner off < /dev/null > /dev/null 2>&1 || true
}

# The stopped VM's disk compacted, so the round's space comes back to the Mac; a wrong path fails silently, so its
# output and status are kept.
vm_compact() { # LOG DISK
  local before rc=0
  before=$(du -sh "$(dirname "$2")" 2> /dev/null | cut -f1)
  prl_disk_tool compact --hdd "$2" > "${1%.txt}-compact.txt" 2>&1 || rc=$?
  vm_say "$1" "compact rc=$rc: $before -> $(du -sh "$(dirname "$2")" 2> /dev/null | cut -f1)"
}

# A step's log name: NAME.log for the main run, NAME-STEP.log for the others (as matrix.sh names them).
vm_log_name() { # NAME STEP
  if [ "$2" = main ]; then echo "$1.log"; else echo "$1-$2.log"; fi
}

vm_role() { # STEP
  case $1 in
    main) echo main ;;
    fresh-*) echo fresh ;;
    rep*) echo repeat ;;
    mpv-*) echo mpv ;;
    rows) echo rerun ;;
    rows[0-9]*) echo repeat ;;
    *) echo "$1" ;;
  esac
}

# A step's log as COMMAND prints it from the guest, read again while it comes back without its EXIT line, three
# reads at most: one read gave nothing back for two of the P1 Part 5 Windows round's steps, whose logs ended EXIT 0.
vm_read_log() { # COMMAND...
  local text try
  for try in 1 2 3; do
    text=$("$@" 2> /dev/null)
    if printf '%s\n' "$text" | LC_ALL=C grep -q '^EXIT [0-9]'; then
      break
    fi
    [ "$try" = 3 ] || sleep "$VM_POLL"
  done
  printf '%s\n' "$text"
}

# A step's log from the guest, with its QOE-RUN line, into build/qoe and the manifest; the round's server and host
# logs linked beside it, for report.py. TEXT is the guest log's text on stdin. Prints the step's exit.
vm_collect() { # ROOT NAME TARGET STEP ONLY SKIP KIND
  local root=$1 name=$2 target=$3 step=$4 only=$5 skip=$6 kind=$7 out=$1/build/qoe log status
  log=$(vm_log_name "$name" "$step")
  {
    qoe_header "$root" "${log%.log}" "$target" "$only" "$skip" "$([ "$kind" = profile ] && echo true || echo false)"
    LC_ALL=C tr -d '\r'
  } > "$out/$log"
  status=$(LC_ALL=C sed -n 's/^EXIT \([0-9][0-9]*\).*/\1/p' "$out/$log" | tail -1)
  qoe_note "$out/$name-manifest.json" "$name" "$target" "$(vm_role "$step")" "$log" "${status:-1}"
  for suffix in server.csv server2.csv host.csv; do
    if [ "$step" != main ]; then
      ln -sf "$name-$suffix" "$out/${log%.log}-$suffix"
    fi
  done
  if qoe_tool_failed "$out/$log" "${status:-1}"; then
    echo "$step: the tool failed itself (exit ${status:-?}); run the step again" >&2
  fi
  echo "${status:-1}"
}
