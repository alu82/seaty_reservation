#!/usr/bin/env bash
# Extract Ubuntu packages into the user's home; never install system packages.
set -euo pipefail

source /etc/os-release
if [[ "$ID" != ubuntu || "$VERSION_ID" != 26.04 || "$(uname -m)" != aarch64 ]]; then
  echo "This helper supports Ubuntu 26.04 ARM64 only." >&2
  exit 1
fi

tool_dir="${XDG_DATA_HOME:-$HOME/.local/share}/seaty-dev"
mkdir -p "$tool_dir/debs" "$tool_dir/root" "$tool_dir/bin"

(
  cd "$tool_dir/debs"
  apt-get download gcc-15-aarch64-linux-gnu cpp-15-aarch64-linux-gnu \
    gcc-15-base libgcc-15-dev libc6-dev linux-libc-dev libisl23 libmpc3 \
    libmpfr6 libgmp10 libzstd1 zlib1g make libinotifytools0 inotify-tools
  for package in ./*.deb; do
    dpkg-deb -x "$package" "$tool_dir/root"
  done
)

# The libc linker script refers to a development archive absent from /usr.
sed -i "s|/usr/lib/aarch64-linux-gnu/libc_nonshared.a|$tool_dir/root/usr/lib/aarch64-linux-gnu/libc_nonshared.a|g" \
  "$tool_dir/root/usr/lib/aarch64-linux-gnu/libc.so"

for tool in cc gcc make inotifywait; do
  cat > "$tool_dir/bin/$tool" <<'SH'
#!/bin/sh
tool_root="$(CDPATH= cd -- "$(dirname -- "$0")/../root" && pwd)"
export LD_LIBRARY_PATH="$tool_root/usr/lib/aarch64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LIBRARY_PATH="$tool_root/usr/lib/aarch64-linux-gnu:$tool_root/usr/lib/gcc/aarch64-linux-gnu/15"
case "$(basename -- "$0")" in
  cc|gcc)
    exec "$tool_root/usr/bin/aarch64-linux-gnu-gcc-15" \
      -B"$tool_root/usr/lib/gcc/aarch64-linux-gnu/15/" \
      -B"$tool_root/usr/lib/aarch64-linux-gnu/" \
      -isystem "$tool_root/usr/include" \
      -isystem "$tool_root/usr/include/aarch64-linux-gnu" "$@"
    ;;
  *) exec "$tool_root/usr/bin/$(basename -- "$0")" "$@" ;;
esac
SH
  chmod +x "$tool_dir/bin/$tool"
done

echo "Local build tools installed in $tool_dir/bin"
echo "Add that directory to PATH before running mise exec -- mix setup."
