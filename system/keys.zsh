# pubkey -- copy my public key to the clipboard, ed25519 first, RSA as a
# fallback; print it when there is no clipboard tool.
pubkey() {
  local key
  for key in ~/.ssh/id_ed25519.pub ~/.ssh/id_rsa.pub; do
    if [[ -r "$key" ]]; then
      if clip < "$key"; then
        echo "=> $key copied to the clipboard."
      else
        echo "=> no clipboard tool found; $key printed above." >&2
      fi
      return 0
    fi
  done
  echo "pubkey: no ~/.ssh/id_ed25519.pub or ~/.ssh/id_rsa.pub" >&2
  return 1
}
