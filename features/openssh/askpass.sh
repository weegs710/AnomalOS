# ssh runs this whenever it needs input: the question arrives as $1, the answer goes to stdout, everything human goes to the tty
prompt=${1:-}

if ! { : </dev/tty; } 2>/dev/null; then
  echo "ssh-askpass-yubikey: no terminal to ask on" >&2
  exit 1
fi

ask_hidden() {
  local answer
  printf '%s' "$1" >/dev/tty
  IFS= read -rs answer </dev/tty
  printf '\n' >/dev/tty
  printf '%s\n' "$answer"
}

ask_visible() {
  local answer
  printf '%s' "$1" >/dev/tty
  IFS= read -r answer </dev/tty
  printf '%s\n' "$answer"
}

yubikey_present() {
  local uevent
  for uevent in /sys/class/hidraw/hidraw*/device/uevent; do
    [[ -r $uevent && $(<"$uevent") == *:00001050:* ]] && return 0
  done
  return 1
}

unlock() {
  age -d -i "$HOME/.config/age/fido2-$1.txt" "$HOME/.config/age/ssh-passphrase.age"
}

case $prompt in
*/id_mldsa44_ed25519* | */id_ecdsa_github*) ;;
*yes/no* | Username*)
  ask_visible "$prompt"
  exit
  ;;
*)
  ask_hidden "$prompt"
  exit
  ;;
esac

# a session that came in over ssh has nobody at the machine to touch the key
if [[ -z ${SSH_CONNECTION:-} ]] && yubikey_present; then
  key=${prompt##*/}
  echo "unlocking ${key%%[\"\': ]*} with the yubikey" >/dev/tty
  if passphrase=$(unlock main 2>/dev/tty); then
    printf '%s\n' "$passphrase"
    exit
  fi
  # trying the backup unasked would spend a PIN attempt on the wrong key
  typed=$(ask_hidden "main yubikey did not unlock it. enter for the backup yubikey, or type the passphrase: ")
  if [[ -n $typed ]]; then
    printf '%s\n' "$typed"
    exit
  fi
  if passphrase=$(unlock backup 2>/dev/tty); then
    printf '%s\n' "$passphrase"
    exit
  fi
fi

ask_hidden "$prompt"
