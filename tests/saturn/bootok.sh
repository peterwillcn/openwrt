#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Exercise saturn-bootok boot confirmation and stale saturn-pending cleanup.
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/overlay" "$tmp/bin"
cat >"$tmp/bin/fw_printenv" <<'EOF'
#!/bin/sh
exit 0
EOF
cat >"$tmp/bin/fw_setenv" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$tmp/bin/fw_printenv" "$tmp/bin/fw_setenv"
PATH="$tmp/bin:$PATH"

touch "$tmp/saturn.env"
echo 'ubi0:rootfs_data /overlay ubifs rw,noatime 0 0' >"$tmp/mounts"

sed -e "s|/lib/upgrade/platform.sh|$tmp/platform.sh|g" \
    -e "s|/proc/|$tmp/|g" \
    -e "s|/overlay/|$tmp/overlay/|g" \
    target/linux/cortina/base-files/etc/init.d/saturn-bootok >"$tmp/bootok.sh"

cat >"$tmp/platform.sh" <<EOF
SATURN_ENV=$tmp/saturn.env
saturn_env_get() {
	case "\$1" in
		bootcmd) cat "$tmp/env_bootcmd" ;;
		upgrade_available) cat "$tmp/env_ua" ;;
		bootcount) cat "$tmp/env_bc" ;;
		*) return 1 ;;
	esac
}
saturn_env_pair() { [ "\$(cat "$tmp/env_pair")" = 1 ]; }
saturn_env_layout() { printf '%s\n' redundant; }
saturn_env_update() {
	while read -r k v; do
		case "\$k" in
			upgrade_available) printf '%s\n' "\$v" >"$tmp/env_ua" ;;
			bootcount) printf '%s\n' "\$v" >"$tmp/env_bc" ;;
		esac
	done
	printf '1\n' >>"$tmp/env_updates"
}
EOF

logger() { printf '%s\n' "$*" >>"$tmp/log"; }
sync() { :; }

. "$tmp/bootok.sh"

# 1. Rollback to B (mtdblock7): bootcmd=process1, ua=0, stale saturn-pending for A (4).
#    Must delete stale saturn-pending without touching env.
echo 'console=ttyS0,115200 root=/dev/mtdblock7 rootfstype=squashfs' >"$tmp/cmdline"
echo 'run uboot2 || run setparts process1 setbootargs setdtbargs b' >"$tmp/env_bootcmd"
echo 0 >"$tmp/env_ua"
echo 0 >"$tmp/env_bc"
echo 1 >"$tmp/env_pair"
: >"$tmp/env_updates"
mkdir -p "$tmp/overlay/saturn-pending/upper"
echo 4 >"$tmp/overlay/saturn-pending/root"
boot
test ! -e "$tmp/overlay/saturn-pending"
test ! -s "$tmp/env_updates"
grep -q 'Cleared stale .*saturn-pending for rolled-back slot (root=mtdblock4)' "$tmp/log"

# 2. Manual temporary boot into B while upgrade to A is still pending (bootcmd=process0, ua=1).
#    Must NOT clear upgrade_available and must NOT delete saturn-pending.
: >"$tmp/log"
echo 'run uboot2 || run setparts process0 setbootargs setdtbargs b' >"$tmp/env_bootcmd"
echo 1 >"$tmp/env_ua"
echo 1 >"$tmp/env_bc"
: >"$tmp/env_updates"
mkdir -p "$tmp/overlay/saturn-pending/upper"
echo 4 >"$tmp/overlay/saturn-pending/root"
boot
test -d "$tmp/overlay/saturn-pending"
test "$(cat "$tmp/env_ua")" = 1
test "$(cat "$tmp/env_bc")" = 1
test ! -s "$tmp/env_updates"

# 3. Normal confirmed upgrade into A (mtdblock4): bootcmd=process0, ua=1.
#    Must clear upgrade_available=0 and bootcount=0.
#    If saturn-pending still targets the current slot (failed restore), must preserve it.
echo 'console=ttyS0,115200 root=/dev/mtdblock4 rootfstype=erofs' >"$tmp/cmdline"
echo 'run setparts process0 setbootargs setdtbargs b' >"$tmp/env_bootcmd"
echo 1 >"$tmp/env_ua"
echo 1 >"$tmp/env_bc"
: >"$tmp/env_updates"
boot
test "$(cat "$tmp/env_ua")" = 0
test "$(cat "$tmp/env_bc")" = 0
test "$(wc -l <"$tmp/env_updates")" = 1
test -d "$tmp/overlay/saturn-pending"

# 4. Divergent env pair must block cleanup as well as env update.
echo 'console=ttyS0,115200 root=/dev/mtdblock7 rootfstype=squashfs' >"$tmp/cmdline"
echo 'run setparts process1 setbootargs setdtbargs b' >"$tmp/env_bootcmd"
echo 0 >"$tmp/env_ua"
echo 0 >"$tmp/env_pair"
boot
test -d "$tmp/overlay/saturn-pending"

# 5. Stale saturn-pending.used on confirmed slot is cleaned up.
echo 1 >"$tmp/env_pair"
rm -rf "$tmp/overlay/saturn-pending"
mkdir -p "$tmp/overlay/saturn-pending.used"
boot
test ! -e "$tmp/overlay/saturn-pending.used"

echo "Saturn saturn-bootok confirmation and rollback pending cleanup tests passed"
