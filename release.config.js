module.exports = {
  "branches": ["main"],
  "plugins": [
    ["@semantic-release/commit-analyzer", {
      "preset": "angular",
      // Release the toolchain update in #123 as a patch.
      "releaseRules": [
        { "hash": "13adb116c3392446c582934835829783f73cbb9e", "release": "patch" }
      ],
      "parserOpts": {
        "noteKeywords": ["BREAKING CHANGE", "BREAKING CHANGES", "BREAKING"]
      }
    }],
    ["@semantic-release/release-notes-generator", {
      "preset": "angular",
    }],
    ["@semantic-release/changelog", {
      "changelogFile": "CHANGELOG.md"
    }],
    [
      "@semantic-release/github", {
        "assets": [
          { "path": "AmplitudeCore.zip" },
          { "path": "AmplitudeCoreNoUIKit.zip" },
        ]
      }],
      [
        "semantic-release-replace-plugin",
        {
          "replacements": [
            {
              "files": ["Package.swift", "Package@swift-6.4.swift"],
              "from": "https://github.com/amplitude/AmplitudeCore-Swift/releases/download/v.*/AmplitudeCore",
              "to": "https://github.com/amplitude/AmplitudeCore-Swift/releases/download/v${nextRelease.version}/AmplitudeCore",
              "results": [
                {
                  "file": "Package.swift",
                  "hasChanged": true,
                  "numMatches": 2,
                  "numReplacements": 2
                },
                {
                  "file": "Package@swift-6.4.swift",
                  "hasChanged": true,
                  "numMatches": 2,
                  "numReplacements": 2
                }
              ],
              "countMatches": true
            },
            {
              "files": ["Sources/AmplitudeCore/Constants.swift"],
              "from": "SDK_VERSION = \".*\"",
              "to": "SDK_VERSION = \"${nextRelease.version}\"",
              "results": [
                {
                  "file": "Sources/AmplitudeCore/Constants.swift",
                  "hasChanged": true,
                  "numMatches": 1,
                  "numReplacements": 1
                }
              ],
              "countMatches": true
            },
          ]
        }
      ],
      ["@semantic-release/exec", {
        "prepareCmd": "cat docs/Carthage/AmplitudeCore.json | jq --arg RELEASE '${nextRelease.version}' '. + {$RELEASE: \"https://github.com/amplitude/AmplitudeCore-Swift/releases/download/v\\($RELEASE)/AmplitudeCore.zip\"}' > docs/Carthage/AmplitudeCore.json.tmp && mv docs/Carthage/AmplitudeCore.json.tmp docs/Carthage/AmplitudeCore.json"
      }],
      ["@semantic-release/git", {
        "assets": ["CHANGELOG.md", "Package.swift", "Package@swift-6.4.swift", "docs/Carthage/AmplitudeCore.json", "Sources/AmplitudeCore/Constants.swift"],
        "message": "chore(release): ${nextRelease.version} [skip ci]\n\n${nextRelease.notes}"
      }],
    ],
  }
