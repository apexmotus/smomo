// https://docs.expo.dev/guides/using-eslint/
const { defineConfig } = require('eslint/config');
const expoConfig = require("eslint-config-expo/flat");

module.exports = defineConfig([
  expoConfig,
  {
    rules: {
      // HTML-entity escaping is a web concern; React Native <Text> would print `&apos;` literally.
      "react/no-unescaped-entities": "off",
    },
  },
  {
    ignores: ["dist/*"],
  }
]);
