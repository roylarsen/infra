# Packages the cluster storage drivers need on every node: open-iscsi for
# synology-csi (iSCSI) and nfs-common for csi-driver-nfs. A VM's own
# provisioners only run when it is created, so this runs on existing nodes
# too, and again whenever the script changes or a node is replaced.
locals {
  storage_prereqs_script = [
    "sudo DEBIAN_FRONTEND=noninteractive apt-get update -q",
    "sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q open-iscsi nfs-common",
    "sudo systemctl enable --now iscsid",
  ]

  node_vm_ids = merge(
    { (local.node_names[0]) = proxmox_vm_qemu.server.id },
    { for i, vm in proxmox_vm_qemu.agent : local.node_names[i + 1] => vm.id },
  )
}

resource "null_resource" "storage_prereqs" {
  for_each = { for i, name in local.node_names : name => local.node_ips[i] }

  triggers = {
    vm_id  = local.node_vm_ids[each.key]
    script = sha256(join("\n", local.storage_prereqs_script))
  }

  connection {
    type        = "ssh"
    host        = each.value
    user        = var.ci_user
    private_key = tls_private_key.ssh.private_key_openssh
    timeout     = "10m"
  }

  provisioner "remote-exec" {
    inline = local.storage_prereqs_script
  }
}
