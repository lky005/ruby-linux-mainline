#!/bin/bash
# Scan tracked and untracked text files for device/personal secrets.
# Only prints file:line and a rule id, never the matched text.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
cd "$REPO"

files=()
files_no_patches=()
while IFS= read -r -d '' f; do
	files+=("$f")
	case "$f" in
		patches/*) ;;
		*) files_no_patches+=("$f") ;;
	esac
done < <(git ls-files -z --cached --others --exclude-standard)

hits=0

# usage: scan_rule <id> <regex> [allow-literal ...]
scan_rule() {
	local id=$1 pat=$2
	shift 2
	local allow=("$@")
	local line f ln text ok a
	while IFS= read -r line; do
		f=${line%%:*}
		line=${line#*:}
		ln=${line%%:*}
		text=${line#*:}
		ok=0
		for a in "${allow[@]}"; do
			case "$text" in
				*"$a"*) ok=1 ;;
			esac
		done
		[ "$ok" = 1 ] && continue
		echo "$f:$ln rule=$id"
		hits=$((hits + 1))
	done < <(printf '%s\0' "${files[@]}" | xargs -0 -r grep -nEH -I -- "$pat" 2>/dev/null || true)
}

# R1 personal home paths (the project account /home/ruby is expected)
scan_rule personal_home_path '/home/[A-Za-z0-9_][A-Za-z0-9_.-]*' '/home/ruby'
# R2 Windows user profile paths
scan_rule windows_user_path '[A-Za-z]:[\\/]Users[\\/]'
# R3 host drive mounts (the WSL example /mnt/c/... placeholder is allowed)
scan_rule host_drive_mount '/mnt/[a-z]/' '/mnt/c/...'
# R4 literal UUID (device PARTUUID / activity identifiers)
scan_rule literal_uuid '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
# R5 literal MAC address
scan_rule mac_address '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}'
# R6 hardcoded login password passed to chpasswd
scan_rule hardcoded_password "echo ['\"]?(ruby|root):[^$'\"[:space:]]"
# R7 private key material
scan_rule private_key 'BEGIN [A-Z ]*PRIVATE KEY'
# R8 Wi-Fi PSK literal
scan_rule wifi_psk '(wifi-sec\.)?psk=["'"'"']?[A-Za-z0-9]'
# R9 email addresses outside upstream patch headers (unit names like
# getty@tty1.service are filtered by suffix)
scan_email() {
	local line f ln text addr
	while IFS= read -r line; do
		f=${line%%:*}
		line=${line#*:}
		ln=${line%%:*}
		text=${line#*:}
		while IFS= read -r addr; do
			[ -n "$addr" ] || continue
			case "$addr" in
				*users.noreply.github.com) continue ;;
				*.service|*.target|*.socket|*.conf|*.timer|*.mount|*.path|*.desktop) continue ;;
			esac
			echo "$f:$ln rule=email_address"
			hits=$((hits + 1))
		done < <(printf '%s\n' "$text" | \
			grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' 2>/dev/null || true)
	done < <(printf '%s\0' "${files_no_patches[@]}" | \
		xargs -0 -r grep -nEH -I -- '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' 2>/dev/null || true)
}
scan_email

if [ "$hits" -ne 0 ]; then
	echo "privacy-scan: $hits hit(s)" >&2
	exit 1
fi
echo "privacy-scan: 0 hits (${#files[@]} files)"
