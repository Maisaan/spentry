// Template PNGs for native toolbars and menus: React Native's image loader can't resolve asset-catalog
// symbols (it appends .png to the name), so these go through require() and need iconRenderingMode="template".
export const ICONSAX_TOOLBAR_ICONS = {
  add: require('../../assets/icons/iconsax-add.png'),
  arrowLeft: require('../../assets/icons/iconsax-arrow-left.png'),
  arrowRight: require('../../assets/icons/iconsax-arrow-right.png'),
  clipboardImport: require('../../assets/icons/iconsax-clipboard-import.png'),
  edit: require('../../assets/icons/iconsax-edit.png'),
  home: require('../../assets/icons/iconsax-home.png'),
  logout: require('../../assets/icons/iconsax-logout.png'),
  moneySend: require('../../assets/icons/iconsax-money-send.png'),
  more: require('../../assets/icons/iconsax-more.png'),
  percentageCircle: require('../../assets/icons/iconsax-percentage-circle.png'),
  profileCircle: require('../../assets/icons/iconsax-profile-circle.png'),
  setting: require('../../assets/icons/iconsax-setting.png'),
  trash: require('../../assets/icons/iconsax-trash.png'),
  userAdd: require('../../assets/icons/iconsax-user-add.png'),
};
