#!/usr/bin/env bash
# Exercise the archive without reaching the real service manager or compositor.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
archive="$(realpath "$1")"
(cd "$(dirname "$archive")" && sha256sum -c "$(basename "$archive").sha256")
tar xzf "$archive" --strip-components=1 -C "$root"
cd "$root"
export HOME="$root/home" XDG_CONFIG_HOME="$root/config" XDG_DATA_HOME="$root/share" XDG_BIN_HOME="$root/bin"
export PATH="$root/fake:$root/bin:/usr/bin:/bin"
export UNIT="$root/config/systemd/user/dozed.service"
mkdir -p fake "$HOME"
cat >fake/systemctl <<'STUB'
#!/usr/bin/env bash
case "$*" in
    "--user show -P UnitPath") echo "$XDG_CONFIG_HOME/systemd/user" ;;
    "--user show -P FragmentPath dozed.service") echo "${FRAGMENT:-$UNIT}" ;;
    "--user show -P DropInPaths dozed.service") echo "${OVERRIDES:-}" ;;
    "--user is-active --quiet dozed.service") [[ -f "$HOME/active" ]] ;;
    "--user daemon-reload"|"--user disable --now dozed.service") echo "$*" >>"$HOME/log" ;;
    "--user restart dozed.service")
        echo "$*" >>"$HOME/log"
        if [[ -f "$HOME/fail" ]]; then rm "$HOME/fail"; exit 1; fi ;;
    *) exit 1 ;;
esac
STUB
chmod +x fake/systemctl
./install.sh --no-helper
grep -q '^ExecStart=.* --dry-run$' "$UNIT"
for file in dozed dozed-gui dozectl dozed-setup; do test -x "bin/$file"; done
dozed-setup | grep 'allow-live'
touch "$HOME/active"
cat >bin/dozectl <<'STUB'
#!/bin/sh
test "$1" = status
STUB
: >"$HOME/log"
dozed-setup allow-live <<<no
if FRAGMENT=/other dozed-setup allow-live <<<yes; then exit 1; fi
if OVERRIDES=custom.conf dozed-setup allow-live <<<yes; then exit 1; fi
[[ ! -s $HOME/log ]]
grep -q '^ExecStart=.* --dry-run$' "$UNIT"
touch "$HOME/fail"
if dozed-setup allow-live <<<yes; then exit 1; fi
grep -q '^ExecStart=.* --dry-run$' "$UNIT"
: >"$HOME/log"
dozed-setup allow-live <<<yes
grep -q '^ExecStart=.* --live$' "$UNIT"
diff -u <(printf '%s\n' '--user daemon-reload' '--user restart dozed.service') "$HOME/log"
dozed-setup dry-run <<<yes
grep -q '^ExecStart=.* --dry-run$' "$UNIT"
dozed-setup allow-live <<<yes
touch "$HOME/fail"
if dozed-setup dry-run <<<yes; then exit 1; fi
grep -q '^ExecStart=.* --dry-run$' "$UNIT"
sed -i '/^ExecStart=/s/$/ --custom/' "$UNIT"
if dozed-setup allow-live <<<yes; then exit 1; fi
grep -q '^ExecStart=.* --dry-run --custom$' "$UNIT"
./install.sh --uninstall --no-helper
[[ ! -e $UNIT && ! -e bin/dozed-setup && -e config/dozed/config.toml ]]
echo "Bundle and setup checks passed."
