# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=saturn-mvl88x3310-fw
PKG_VERSION:=0.3.10.0
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/saturn-mvl88x3310-fw
  SECTION:=firmware
  CATEGORY:=Firmware
  TITLE:=Marvell 88X3310 10G PHY firmware for Nokia XS-010X-Q
  DEPENDS:=@TARGET_cortina_saturn
  PKGARCH:=all
endef

define Package/saturn-mvl88x3310-fw/description
  RAM firmware (mvl_10gphy_fw.hdr, v0.3.10.0) for the Marvell 88X3310
  10GBASE-T / NBASE-T PHY on Nokia XS-010X-Q (Cortina Saturn).
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
endef

define Package/saturn-mvl88x3310-fw/install
	$(INSTALL_DIR) $(1)/lib/firmware
	$(INSTALL_DATA) ./files/mvl_10gphy_fw.hdr $(1)/lib/firmware/mvl_10gphy_fw.hdr
endef

$(eval $(call BuildPackage,saturn-mvl88x3310-fw))
