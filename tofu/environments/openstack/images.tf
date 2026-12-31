# Debian cloud image for the instances. How to update: tofu/README.md.
locals {
  # Build and checksum belong together, always change both.
  debian_13_build  = "20261209-2687"
  debian_13_sha512 = "5edd7292735159fc16780bd3a4316e35a3efd1cfd0bf4f8696ebb59142c764d793a4b274bbae704c7cf63b8de8dc8bff03ac8ec2c4f6e1d5e7bd0d13607afb9b"
  debian_13_file   = "debian-13-genericcloud-amd64-${local.debian_13_build}.qcow2"
}

# The control node downloads the file and uploads it to OpenStack.
resource "openstack_images_image_v2" "debian_13" {
  name             = "debian-13"
  image_source_url = "https://cloud.debian.org/images/cloud/trixie/${local.debian_13_build}/${local.debian_13_file}"
  container_format = "bare"
  disk_format      = "qcow2"
  min_disk_gb      = 3
  visibility       = "public"

  lifecycle {
    # The provider only checks the upload, not the download. OpenStack calculates
    # the SHA-512 of what it received, so compare that with the one from Debian.
    postcondition {
      condition     = self.properties["os_hash_value"] == local.debian_13_sha512
      error_message = "The image has the wrong checksum, do not use it. See \"Image for the instances\" in tofu/README.md."
    }
  }
}
