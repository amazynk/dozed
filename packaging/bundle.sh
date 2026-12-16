#!/usr/bin/env bash
# Run on the target Linux architecture after cargo build --locked --release --workspace.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Linux ]] || { echo "Build this bundle on Linux." >&2; exit 1; }
version="$(target/release/dozed --version | awk '{print $2}')"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="dozed-$version-linux-$(uname -m)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
root="$stage/$name"
mkdir -p "$root/target/release" "$root/packaging" "$root/docs" target/bundles
cp target/release/{dozed,dozectl,dozed-gui} "$root/target/release/"
cp -R packaging/{install.sh,dozed-setup,dozed.service,dozed-gui.desktop,icons} "$root/packaging/"
cp -R LICENSE README.md helpers "$root/"
cp docs/{using,cpu-power}.md "$root/docs/"
cat > "$root/install.sh" <<'INSTALL'
#!/usr/bin/env bash
set -eu
exec "$(dirname "$0")/packaging/install.sh" --no-build "$@"
INSTALL
chmod +x "$root/install.sh"
cat > "$root/INSTALL.txt" <<'GUIDE'
Open a terminal in this folder on Linux. Run these commands as your own user.

  ./install.sh
  systemctl --user enable --now dozed.service
  ~/.local/bin/dozed-setup

A fresh install starts in dry-run. Dozed records what it would pause.
It needs a systemd user session, cgroup v2 and a supported desktop.
See docs/using.md for the next steps. Keep this folder for ./install.sh --uninstall.
GUIDE
tar -czf "target/bundles/$name.tar.gz" -C "$stage" "$name"
cd target/bundles
sha256sum "$name.tar.gz" > "$name.tar.gz.sha256"
echo "Built $name.tar.gz"
