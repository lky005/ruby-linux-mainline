#!/bin/sh
# rubyssh: SSH into the ruby device (MT6877).
#   rubyssh ...          -> rootfs :2222 if open, else initramfs :22
#   rubyssh -r ...       -> force Ubuntu rootfs (dropbear, :2222)
#   rubyssh -i ...       -> force initramfs (dropbear, :22)
#
# Auth: key first, then password. The initramfs dropbear only accepts a
# password (the L7 rootfs key is not installed there), so a key-only client
# fails on :22 with "Permission denied (publickey,password)".
#   RUBY_HOST  default 192.168.7.2
#   RUBY_KEY   default ~/.ssh/ruby_key
#   RUBY_PASS  password for password auth (required if no key)
port=""
case "${1:-}" in
	-i)
		port=22
		shift
		;;
	-r)
		port=2222
		shift
		;;
esac

HOST=${RUBY_HOST:-192.168.7.2}
KEY=${RUBY_KEY:-~/.ssh/ruby_key}
PASS=${RUBY_PASS:-}
COMMON="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 -o LogLevel=ERROR"

if [ -z "$port" ]; then
	if RUBY_HOST="$HOST" python3 -c '
import os, socket, sys
host = os.environ.get("RUBY_HOST", "192.168.7.2")
try:
    s = socket.create_connection((host, 2222), timeout=0.4)
    s.close()
    sys.exit(0)
except OSError:
    sys.exit(1)
' 2>/dev/null; then
		port=2222
	else
		port=22
		echo "[rubyssh] :2222 unavailable (no UFS rootfs), using initramfs :22" >&2
	fi
fi

# Pick an auth method and detect whether the device can still allocate a PTY.
# L7 switch_root moves devtmpfs away, so the initramfs dropbear's /dev/ptmx
# disappears and pty-req fails ("PTY allocation request failed").
probe=$(ssh -tt -i "$KEY" -p "$port" $COMMON -o BatchMode=yes \
	root@"$HOST" true </dev/null 2>&1)
auth=key
case $probe in
*"Permission denied"*|*"no supported authentication"*)
	auth=
	;;
esac

if [ -z "$auth" ]; then
	if ! command -v sshpass >/dev/null 2>&1; then
		echo "[rubyssh] key rejected on $HOST:$port and sshpass is not installed" >&2
		exit 255
	fi
	probe=$(SSHPASS="$PASS" sshpass -e ssh -tt -p "$port" $COMMON \
		-o PreferredAuthentications=password \
		root@"$HOST" true </dev/null 2>&1)
	case $probe in
	*"Permission denied"*)
		echo "[rubyssh] auth failed on $HOST:$port (key + password)" >&2
		exit 255
		;;
	esac
	auth=pass
fi

tty_opt=
case $probe in
*"PTY allocation request failed"*)
	tty_opt=-T
	echo "[rubyssh] device PTY unavailable (initramfs /dev/ptmx gone); using no-tty session" >&2
	;;
esac

if [ -n "$tty_opt" ] && [ "$#" -eq 0 ]; then
	set -- 'exec sh -i'
fi

if [ "$auth" = pass ]; then
	export SSHPASS="$PASS"
	exec sshpass -e ssh -p "$port" $COMMON -o PreferredAuthentications=password \
		$tty_opt root@"$HOST" "$@"
fi
exec ssh -i "$KEY" -p "$port" $COMMON $tty_opt root@"$HOST" "$@"
