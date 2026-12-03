#
# Copyright (C) 2008-2014 The LuCI Team <luci@lists.subsignal.org>
#
# This is free software, licensed under the Apache License, Version 2.0 .
#

include $(TOPDIR)/rules.mk

PKG_LICENSE:=Apache-2.0

LUCI_TITLE:=QoS over Nftables
LUCI_DEPENDS:=+luci-base +luci-compat +nft-qos

PKG_MAINTAINER:=Rosy Song <rosysong@rosinson.com>

# OpenWrt LuCI 24.10 source aa4865e8; retain the versions from the R2S build.
PKG_SRC_VERSION:=26.301.70438~ed27a15
PKG_PO_VERSION:=26.301.70438~ed27a15

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
