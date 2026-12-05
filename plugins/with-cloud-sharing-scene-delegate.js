const { withInfoPlist } = require('expo/config-plugins');

// native/CloudSharingSceneDelegate.swift extends Expo's scene delegate to receive household invites.
const SCENE_DELEGATE = '$(PRODUCT_MODULE_NAME).CloudSharingSceneDelegate';

module.exports = function withCloudSharingSceneDelegate(config) {
  return withInfoPlist(config, (modConfig) => {
    const sceneConfigurations = modConfig.modResults.UIApplicationSceneManifest?.UISceneConfigurations;
    const appScenes = sceneConfigurations?.UIWindowSceneSessionRoleApplication;
    if (!Array.isArray(appScenes) || appScenes.length === 0) {
      throw new Error('Info.plist has no application scene to point at CloudSharingSceneDelegate.');
    }
    for (const scene of appScenes) scene.UISceneDelegateClassName = SCENE_DELEGATE;
    return modConfig;
  });
};
