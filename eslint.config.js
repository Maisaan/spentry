// https://docs.expo.dev/guides/using-eslint/
const { defineConfig } = require('eslint/config');
const expoConfig = require('eslint-config-expo/flat');

module.exports = defineConfig([
  expoConfig,
  {
    ignores: ['dist/*'],
  },
  {
    rules: {
      'no-restricted-imports': [
        'error',
        {
          paths: [
            {
              name: 'react-native',
              importNames: ['Switch'],
              message:
                "React Native's Switch keeps the pre-iOS 26 size and sits off-center in rows. Use NativeSwitch from @/components/native-switch.",
            },
          ],
        },
      ],
    },
  },
]);
