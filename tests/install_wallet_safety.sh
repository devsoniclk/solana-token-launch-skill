#!/usr/bin/env bash
# Offline contract test: installer must not create keys or alter CLI config.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin" "$WORK/project/scripts" "$WORK/home"
cp "$ROOT/scripts/install.sh" "$WORK/project/scripts/"
export HOME="$WORK/home"
export STUB_LOG="$WORK/forbidden.log"
export TEST_KEYPAIR="$WORK/home/missing-keypair.json"

cat > "$WORK/bin/solana" <<'EOF'
#!/usr/bin/env bash
case "${1:-} ${2:-}" in
    "--version ") echo "solana 2.0.0" ;;
    "config get") printf 'RPC URL: https://example.invalid/?token=synthetic-config-marker\nKeypair Path: %s\n' "$TEST_KEYPAIR" ;;
    *) printf 'solana %s\n' "$*" >> "$STUB_LOG"; exit 99 ;;
esac
EOF
cat > "$WORK/bin/solana-keygen" <<'EOF'
#!/usr/bin/env bash
printf 'solana-keygen %s\n' "$*" >> "$STUB_LOG"
exit 99
EOF
cat > "$WORK/bin/node" <<'EOF'
#!/usr/bin/env bash
echo v20.0.0
EOF
cat > "$WORK/bin/npm" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
 --version) echo 10.0.0 ;;
 install) exit 0 ;;
 *) exit 99 ;;
esac
EOF
for tool in anchor cargo; do
  printf '#!/usr/bin/env bash\necho "%s 1.0.0"\n' "$tool" > "$WORK/bin/$tool"
done
chmod +x "$WORK/bin/"*
export PATH="$WORK/bin:/usr/bin:/bin"

bash "$WORK/project/scripts/install.sh" > "$WORK/run.log"
test ! -e "$TEST_KEYPAIR"
test ! -e "$STUB_LOG"
grep -q 'No keypair was created' "$WORK/run.log"
! grep -Fq 'synthetic-config-marker' "$WORK/run.log" || exit 1
! grep -Fq "$TEST_KEYPAIR" "$WORK/run.log" || exit 1

printf 'sentinel not a signing key\n' > "$TEST_KEYPAIR"
bash "$WORK/project/scripts/install.sh" > "$WORK/run-existing.log"
grep -q 'Configured keypair file exists' "$WORK/run-existing.log"
! grep -Fq 'synthetic-config-marker' "$WORK/run-existing.log" || exit 1
! grep -Fq "$TEST_KEYPAIR" "$WORK/run-existing.log" || exit 1
test "$(cat "$TEST_KEYPAIR")" = 'sentinel not a signing key'
test ! -e "$STUB_LOG"
echo "PASS: missing and existing configured keypairs are left untouched (offline stubs)"
