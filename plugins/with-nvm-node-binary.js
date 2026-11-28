const fs = require('node:fs');
const path = require('node:path');
const { withDangerousMod } = require('expo/config-plugins');

// Xcode script phases don't load the shell profile, so they can't find nvm's node on their own.
// React Native's pod install would pin today's absolute path here, which breaks after an nvm upgrade;
// writing it first (pod install skips an existing file) resolves nvm's default at build time instead.
const XCODE_ENV_LOCAL = `export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
  . "$NVM_DIR/nvm.sh" --no-use
  export NODE_BINARY="$(nvm which default)"
fi
`;

module.exports = function withNvmNodeBinary(config) {
  return withDangerousMod(config, [
    'ios',
    async (modConfig) => {
      const file = path.join(modConfig.modRequest.platformProjectRoot, '.xcode.env.local');
      await fs.promises.writeFile(file, XCODE_ENV_LOCAL);
      return modConfig;
    },
  ]);
};
