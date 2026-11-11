# AD lab VMs (homelab.local). Both were built with `qm create` and imported
# (see imports.tf). What runs *inside* them is managed by ad-powershell-toolkit:
# https://github.com/bjustinhofheins-hash/ad-powershell-toolkit
#
# Settings kept here are the ones that define the VM; provider defaults are left out.
#
# CD-ROM drives are deliberately not managed: the import doesn't capture them, and
# adding a cdrom block would change the drives on running VMs. The install and
# VirtIO ISOs stay attached as built; detach them by hand when no longer needed:
#   qm set <vmid> --ide2 none --ide0 none

# ---------- Domain controller ----------

resource "proxmox_virtual_environment_vm" "ad_dc01" {
  name      = "AD-DC01"
  node_name = var.node_name
  vm_id     = 110
  tags      = ["ad-lab"]

  bios          = "ovmf"
  machine       = "pc-q35-11.1"
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0", "ide2"]
  on_boot       = false

  # Hardware changes apply at the next reboot I choose, never mid-apply on the DC
  reboot_after_update = false

  operating_system {
    type = "win11" # Proxmox uses this type for Server 2022 too
  }

  agent {
    enabled = true
  }

  cpu {
    type    = "host"
    sockets = 1
    cores   = 2
  }

  memory {
    dedicated = 4096
    floating  = 0 # no ballooning: a DC shouldn't have RAM taken away underneath it
  }

  efi_disk {
    datastore_id      = "local-lvm"
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = true
  }

  disk {
    datastore_id = "local-lvm" # SSD
    interface    = "scsi0"
    size         = 40
    file_format  = "raw"
    iothread     = true
    discard      = "on"
    ssd          = true
  }

  network_device {
    bridge      = "vmbr1" # isolated lab bridge, no uplink
    model       = "virtio"
    mac_address = "BC:24:11:B5:B9:69"
  }

  lifecycle {
    prevent_destroy = true      # Terraform refuses any plan that would delete the DC
    ignore_changes  = [started] # power state is not Terraform's job
  }
}

# ---------- Windows 11 client ----------

resource "proxmox_virtual_environment_vm" "win11_cl01" {
  name      = "WIN11-CL01"
  node_name = var.node_name
  vm_id     = 120
  tags      = ["ad-lab"]

  bios          = "ovmf"
  machine       = "pc-q35-11.1"
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0", "ide2"]
  on_boot       = false

  reboot_after_update = false

  operating_system {
    type = "win11"
  }

  agent {
    enabled = true
  }

  cpu {
    type    = "host"
    sockets = 1
    cores   = 2
  }

  memory {
    dedicated = 4096
    floating  = 0
  }

  efi_disk {
    datastore_id      = "vmdata"
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = true
  }

  tpm_state {
    datastore_id = "vmdata"
    version      = "v2.0" # Windows 11 requirement
  }

  disk {
    datastore_id = "vmdata" # 1 TB HDD, LVM-thin
    interface    = "scsi0"
    size         = 64
    file_format  = "raw"
    iothread     = true
    discard      = "on"
  }

  network_device {
    bridge      = "vmbr1"
    model       = "virtio"
    mac_address = "BC:24:11:EF:2E:A7"
  }

  lifecycle {
    ignore_changes = [started]
  }
}
