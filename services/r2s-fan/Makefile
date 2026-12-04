include $(TOPDIR)/rules.mk

PKG_NAME:=r2s-fan
PKG_VERSION:=1.0
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/r2s-fan
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=NanoPi R2S temperature-controlled PWM fan
  DEPENDS:=@TARGET_rockchip_armv8_DEVICE_friendlyarm_nanopi-r2s
  PKGARCH:=all
endef

define Package/r2s-fan/conffiles
/etc/config/r2s-fan
endef

define Build/Compile
endef

define Package/r2s-fan/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/usr/sbin
	$(INSTALL_CONF) ./etc/config/r2s-fan $(1)/etc/config/r2s-fan
	$(INSTALL_BIN) ./etc/init.d/r2s-fan $(1)/etc/init.d/r2s-fan
	$(INSTALL_BIN) ./usr/sbin/r2s-fan $(1)/usr/sbin/r2s-fan
endef

$(eval $(call BuildPackage,r2s-fan))
