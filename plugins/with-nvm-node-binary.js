const fs = require('node:fs');
const path = require('node:path');
const { withDangerousMod } = require('expo/config-plugins');

// Xcode script phases don't load the shell profile, so they can't find nvm's node on their own.
// React Native's pod install would pin today's absolute path here, which breaks after an nvm upgrade;
// writing it first (pod install skips an existing file) resolves node at build time instead.
// The node on PATH wins, so EAS builders keep the version eas.json asks for; nvm's default is the fallback.
const XCODE_ENV_LOCAL = `export NODE_BINARY="$(command -v node)"
export NVM_DIR="$HOME/.nvm"
if [ -z "$NODE_BINARY" ] && [ -s "$NVM_DIR/nvm.sh" ]; then
  . "$NVM_DIR/nvm.sh" --no-use
  NVM_DEFAULT_NODE="$(nvm which default 2>/dev/null)"
  if [ -x "$NVM_DEFAULT_NODE" ]; then export NODE_BINARY="$NVM_DEFAULT_NODE"; fi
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
