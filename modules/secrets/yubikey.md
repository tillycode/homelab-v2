---
title: YubiKey Setup
---

## Setup

Two YubiKeys. Initiate each YubiKey

```bash
# Fido will be used for PAM and SSH
ykman fido reset
ykman fido access change-pin

# PIV will be used for PKI and age
ykman piv reset
ykman piv access change-pin
ykman piv access change-puk
ykman piv access change-management-key --algorithm AES256 --generate --protect --touch
ykman piv objects generate CHUID
ykman piv objects generate CCC
```

### Setup age

```bash
age-plugin-yubikey --generate
```

### Setup Linux Login

```bash
pamu2fcfg -a -N -o pam://workstation -p 'userpresence=1 pinverification=1 userverification=0'
```

Input the gnome-keyring password for the second prompt.

### Setup SSH

```bash
# for daily used YubiKey (firmware 5.8.0)
lugh -setup -config <(echo '
identities:
- name: ""
  algorithm: ssh-mldsa44-ed25519
  piv-slot: "9a"
  skip-touch: true
- name: "legacy"
  algorithm: ecdsa-sha2-nistp384
  piv-slot: "83"
  allow-non-pq: true
  skip-touch: true
- name: "signing"
  algorithm: ssh-mldsa44-ed25519
  piv-slot: "9c"
')
# for backup YubiKey
lugh -setup -config <(echo '
identities:
- name: ""
  algorithm: ssh-mldsa87-p384
  piv-slot: "9a"
  skip-touch: true
')
```

## Details

### How age-plugin-yubikey and Lugh Works?

They both follow the specification [PIV hybrid keys].
As the time of writing, the specification is still in draft[^1].

- **P-256 private key**: generated inside YubiKey and non-extractable.
- **ML-KEM private key**: generated on the host. Its seed is sealed and stored in YubiKey PIV object `0x5FA100 | slot_id`.
- **Seed sealing key**: from the PIN-protected PIV object Cardholder Iris Images `0x5FC121`.
- **P-256 public key**: cert stored in YubiKey
- **ML-KEM public key**: stored in the certificate extension.

Lugh also has a manifest object at `0x5fa201`.

[PIV hybrid keys]: https://github.com/C2SP/C2SP/blob/deaefb51e21f85c1ba769f423e1fcaf967602b9e/piv-hybrid.md

[^1]: https://github.com/C2SP/C2SP/pull/402
