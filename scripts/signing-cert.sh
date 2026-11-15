#!/bin/sh
# Run manually with the user present: create/import change the login keychain.
set -eu
# Never trace passphrases, including when invoked with sh -x.
set +x
umask 077

CERT_NAME=${CERT_NAME:-Clipnoir Self-Signed}
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
BACKUP="$HOME/.clipnoir-signing"
WORK_DIR=
trap '[ -z "$WORK_DIR" ] || rm -rf "$WORK_DIR"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

die() { printf '%s\n' "$*" >&2; exit 1; }
usage() { die "Usage: $0 <create|import <p12>|status|remove>"; }
temp_dir() { WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/clipnoir-signing.XXXXXXXX"); }

# Match the complete quoted name, not a substring or a regular expression.
identity_hashes() {
    identity_output=$(/usr/bin/security find-identity "$@" -p codesigning) || return 1
    printf '%s\n' "$identity_output" |
        CLIPNOIR_CERT_NAME="$CERT_NAME" /usr/bin/awk '
            BEGIN { name = ENVIRON["CLIPNOIR_CERT_NAME"] }
            index($0, "\"" name "\"") {
                for (i = 1; i <= NF; i++)
                    if (length($i) == 40 && $i !~ /[^[:xdigit:]]/) print $i
            }'
}
status() {
    hashes=$(identity_hashes)
    valid_hashes=$(identity_hashes -v)
    present=missing valid=false sha1=none
    if [ -n "$hashes" ]; then
        present=present
        sha1=$(printf '%s\n' "$hashes" | /usr/bin/head -n 1)
    fi
    [ -z "$valid_hashes" ] || valid=true
    printf 'identity=%s valid=%s sha1=%s\n' "$present" "$valid" "$sha1"
}
refuse_existing() {
    existing_hashes=$(identity_hashes) || die 'Could not inspect signing identities.'
    [ -z "$existing_hashes" ] || die "Identity already exists: $CERT_NAME"
}
import_and_trust() {
    # security import supports only -P for a supplied PKCS#12 passphrase,
    # not a file descriptor/environment source. It is briefly visible in process
    # arguments. Keep tracing disabled and never print the command or passphrase.
    /usr/bin/security import "$1" -k "$KEYCHAIN" -P "$passphrase" -T /usr/bin/codesign
    printf '%s\n' 'Expect a macOS password dialog to trust the code-signing certificate.'
    /usr/bin/security add-trusted-cert -p codeSign -k "$KEYCHAIN" "$WORK_DIR/cert.pem"
}

[ "$#" -ge 1 ] || usage
case "$1" in
    create)
        [ "$#" -eq 1 ] || usage
        refuse_existing
        [ ! -e "$BACKUP" ] && [ ! -L "$BACKUP" ] || die "Backup folder already exists: $BACKUP"
        temp_dir
        # Quote the CN for OpenSSL config syntax; reject line breaks.
        case "$CERT_NAME" in
            *'
'*|*''*) die 'CERT_NAME must be a single line.' ;;
        esac
        escaped_name=$(printf '%s' "$CERT_NAME" | /usr/bin/sed 's/[\\"$]/\\&/g')
        cat > "$WORK_DIR/openssl.cnf" <<EOF
[req]
prompt = no
distinguished_name = subject
x509_extensions = signing
[subject]
CN = "$escaped_name"
[signing]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
        /usr/bin/openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 \
            -config "$WORK_DIR/openssl.cnf" -keyout "$WORK_DIR/key.pem" -out "$WORK_DIR/cert.pem"
        passphrase=$(/usr/bin/openssl rand -base64 24)
        printf '%s\n' "$passphrase" > "$WORK_DIR/passphrase.txt"
        /usr/bin/openssl pkcs12 -export -name "$CERT_NAME" \
            -inkey "$WORK_DIR/key.pem" -in "$WORK_DIR/cert.pem" \
            -out "$WORK_DIR/Clipnoir-Self-Signed.p12" -passout "file:$WORK_DIR/passphrase.txt"
        # Preserve recovery material before any keychain mutation can fail.
        mkdir -m 700 "$BACKUP"
        cp "$WORK_DIR/Clipnoir-Self-Signed.p12" "$WORK_DIR/passphrase.txt" "$BACKUP/"
        chmod 600 "$BACKUP/Clipnoir-Self-Signed.p12" "$BACKUP/passphrase.txt"
        cat > "$BACKUP/README.txt" <<EOF
Clipnoir signing identity: $CERT_NAME
Clipnoir-Self-Signed.p12 contains the certificate and private key, encrypted
with the password in passphrase.txt. Keep both secret and together.
Move both into your password manager, then delete this folder.
Restore from the repository with:
  scripts/signing-cert.sh import /path/to/Clipnoir-Self-Signed.p12
Set CERT_NAME to the identity name above if it differs from the default.
Enter the saved passphrase when prompted; expect a macOS trust dialog.
Never upload this identity to CI.
EOF
        chmod 600 "$BACKUP/README.txt"
        printf 'Recovery backup saved in %s\n' "$BACKUP"
        import_and_trust "$WORK_DIR/Clipnoir-Self-Signed.p12"
        unset passphrase
        status
        ;;
    import)
        [ "$#" -eq 2 ] || usage
        [ -f "$2" ] || die 'PKCS#12 file not found.'
        refuse_existing
        temp_dir
        printf 'PKCS#12 passphrase: ' > /dev/tty
        # Restore terminal echo even if read is interrupted.
        terminal_state=$(stty -g < /dev/tty)
        trap 'stty "$terminal_state" < /dev/tty; [ -z "$WORK_DIR" ] || rm -rf "$WORK_DIR"' EXIT
        stty -echo < /dev/tty
        IFS= read -r passphrase < /dev/tty || die 'Could not read passphrase.'
        stty "$terminal_state" < /dev/tty
        printf '\n' > /dev/tty
        printf '%s\n' "$passphrase" > "$WORK_DIR/passphrase.txt"
        /usr/bin/openssl pkcs12 -in "$2" -clcerts -nokeys \
            -passin "file:$WORK_DIR/passphrase.txt" -out "$WORK_DIR/cert.pem"
        imported_name=$(/usr/bin/openssl x509 -in "$WORK_DIR/cert.pem" -noout \
            -subject -nameopt multiline | /usr/bin/sed -n 's/^ *commonName *= //p')
        [ "$imported_name" = "$CERT_NAME" ] || die 'Certificate CN does not match CERT_NAME.'
        import_and_trust "$2"
        unset passphrase
        status
        ;;
    status)
        [ "$#" -eq 1 ] || usage
        status
        ;;
    remove)
        [ "$#" -eq 1 ] || usage
        hashes=$(identity_hashes)
        [ -n "$hashes" ] || die "Identity missing: $CERT_NAME"
        [ "$(printf '%s\n' "$hashes" | /usr/bin/wc -l | /usr/bin/tr -d ' ')" -eq 1 ] ||
            die 'Multiple matching identities; resolve the ambiguity in Keychain Access.'
        printf 'Delete identity and user trust for %s? [y/N] ' "$CERT_NAME" > /dev/tty
        IFS= read -r answer < /dev/tty
        case "$answer" in
            y|Y) /usr/bin/security delete-identity -Z "$hashes" -t ;;
            *) printf '%s\n' 'Cancelled.'; exit 0 ;;
        esac
        status
        ;;
    *) usage ;;
esac
