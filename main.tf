terraform {
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"

    }
  }

}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  tenant_id       = var.tenant_ip
}


resource "azurerm_resource_group" "ngc-tr" {
  name     = "ngc-terra"
  location = "West Europe"
  tags = {
    environment = "dev"
  }
}

resource "azurerm_virtual_network" "ngc-vn" {
  name                = "ngc-network"
  resource_group_name = azurerm_resource_group.ngc-tr.name
  location            = azurerm_resource_group.ngc-tr.location
  address_space       = ["10.123.0.0/16"]

  tags = {
    environment = "dev"
  }
}

resource "azurerm_subnet" "ngc-subnet" {
  name                 = "ngc-subnet"
  resource_group_name  = azurerm_resource_group.ngc-tr.name
  virtual_network_name = azurerm_virtual_network.ngc-vn.name
  address_prefixes     = ["10.123.1.0/24"]
}

resource "azurerm_network_security_group" "ngc-sg" {
  name                = "ngc-sg"
  location            = azurerm_resource_group.ngc-tr.location
  resource_group_name = azurerm_resource_group.ngc-tr.name
}

resource "azurerm_network_security_rule" "ngc-dev-rule" {
  name                        = "ngc-dev-rule"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.ngc-tr.name
  network_security_group_name = azurerm_network_security_group.ngc-sg.name
}

resource "azurerm_subnet_network_security_group_association" "ngc-sga" {
  subnet_id                 = azurerm_subnet.ngc-subnet.id
  network_security_group_id = azurerm_network_security_group.ngc-sg.id
}

resource "azurerm_public_ip" "ngc-ip" {
  name                = "ngc-ip"
  resource_group_name = azurerm_resource_group.ngc-tr.name
  location            = azurerm_resource_group.ngc-tr.location
  allocation_method   = "Dynamic"
  sku                 = "Basic"

  tags = {
    environment = "dev"
  }
}

resource "azurerm_network_interface" "ngc-nic" {
  name                = "ngc-nic"
  location            = azurerm_resource_group.ngc-tr.location
  resource_group_name = azurerm_resource_group.ngc-tr.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.ngc-subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.ngc-ip.id

  }

  tags = {
    environment = "dev"
  }
}

resource "azurerm_linux_virtual_machine" "ngc-vm" {
  name                  = "ngc-vm"
  resource_group_name   = azurerm_resource_group.ngc-tr.name
  location              = azurerm_resource_group.ngc-tr.location
  size                  = "Standard_B1s"
  admin_username        = "adminuser"
  network_interface_ids = [azurerm_network_interface.ngc-nic.id]

  custom_data = filebase64("customdata.tpl")

  admin_ssh_key {
    username   = "adminuser"
    public_key = file("ngcazurekey.pub")
  }

  os_disk {
    name                 = "ngc-os-disk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts"
    version   = "latest"
  }

  provisioner "local-exec" {
    command = templatefile("${var.host_os}-ssh-script.tpl", {
      hostname     = azurerm_public_ip.ngc-ip.ip_address,
      user         = "adminuser",
      identityfile = "~/.ssh/azurekey"
    })
    interpreter = ["bash", "-c"]
  }


  tags = {
    environment = "dev"
  }
}

data "azurerm_public_ip" "ngc-ip-data" {
  name                = azurerm_public_ip.ngc-ip.name
  resource_group_name = azurerm_resource_group.ngc-tr.name
}

output "public_ip_address" {
  value = "${azurerm_linux_virtual_machine.ngc-vm.name} : ${data.azurerm_public_ip.ngc-ip-data.ip_address}"
}

