module.exports = {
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
  ],
}
