const fs = require('node:fs');
const path = require('node:path');
const { withDangerousMod } = require('expo/config-plugins');

// Native menus, toolbars and SwiftUI views only take symbol names or asset images, so the Iconsax
// icons they show ship as custom SF Symbols in the app's asset catalog.
const SYMBOLS_DIR = 'assets/symbols';

module.exports = function withIconsaxSymbols(config) {
  return withDangerousMod(config, [
    'ios',
    async (modConfig) => {
      const { projectRoot, platformProjectRoot, projectName } = modConfig.modRequest;
      const source = path.join(projectRoot, SYMBOLS_DIR);
      const catalog = path.join(platformProjectRoot, projectName, 'Images.xcassets');
      for (const symbolSet of await fs.promises.readdir(source)) {
        if (!symbolSet.endsWith('.symbolset')) continue;
        await fs.promises.cp(path.join(source, symbolSet), path.join(catalog, symbolSet), { recursive: true });
      }
      return modConfig;
    },
  ]);
};
