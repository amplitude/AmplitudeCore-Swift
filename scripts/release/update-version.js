const { readFile, writeFile } = require("node:fs/promises");
const { resolve } = require("node:path");

const downloadVersion = /(https:\/\/github\.com\/amplitude\/AmplitudeCore-Swift\/releases\/download\/v)[^/"\r\n]+(?=\/AmplitudeCore(?:NoUIKit)?\.zip")/g;
const sdkVersion = /(\bSDK_VERSION = ")[^"\r\n]+(?=")/g;

const versionFiles = [
  { path: "Package.swift", pattern: downloadVersion, expectedMatches: 2 },
  { path: "Package@swift-6.4.swift", pattern: downloadVersion, expectedMatches: 2 },
  { path: "Sources/AmplitudeCore/Constants.swift", pattern: sdkVersion, expectedMatches: 1 },
];

// Served by GitHub Pages; Carthage resolves Core through it.
const carthagePath = "docs/Carthage/AmplitudeCore.json";

async function prepare(_pluginConfig, { cwd, nextRelease }) {
  const updates = [];

  for (const { path, pattern, expectedMatches } of versionFiles) {
    const file = resolve(cwd, path);
    const source = await readFile(file, "utf8");
    let matches = 0;
    let replacements = 0;
    const updated = source.replace(pattern, (match, prefix) => {
      const replacement = prefix + nextRelease.version;
      matches += 1;
      replacements += Number(replacement !== match);
      return replacement;
    });

    if (matches !== expectedMatches || replacements !== expectedMatches) {
      throw new Error(
        `${path}: expected ${expectedMatches} version matches and replacements, ` +
        `found ${matches} matches and ${replacements} replacements`
      );
    }

    updates.push({ file, updated });
  }

  const carthageFile = resolve(cwd, carthagePath);
  const carthage = JSON.parse(await readFile(carthageFile, "utf8"));
  carthage[nextRelease.version] =
    `https://github.com/amplitude/AmplitudeCore-Swift/releases/download/v${nextRelease.version}/AmplitudeCore.zip`;
  updates.push({ file: carthageFile, updated: `${JSON.stringify(carthage, null, 2)}\n` });

  for (const { file, updated } of updates) {
    await writeFile(file, updated, "utf8");
  }
}

module.exports = { prepare };
