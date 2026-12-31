# Where the state is stored and how it is encrypted, see docs/adr/0005.
terraform {
  backend "local" {
    path = var.state_path
  }

  encryption {
    # Derives the encryption key from the passphrase.
    key_provider "pbkdf2" "passphrase" {
      passphrase = var.state_passphrase
    }

    method "aes_gcm" "default" {
      keys = key_provider.pbkdf2.passphrase
    }

    # enforced: stop instead of ever writing or accepting unencrypted data.
    state {
      method   = method.aes_gcm.default
      enforced = true
    }

    # Saved plan files (tofu plan -out) contain the same values as the state.
    plan {
      method   = method.aes_gcm.default
      enforced = true
    }
  }
}
