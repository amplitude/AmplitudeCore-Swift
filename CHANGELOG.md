## [1.6.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.6.3...v1.6.4) (2026-12-16)


### Bug Fixes

* correct OSLogger level filter and drop image paths from crash reports ([#140](https://github.com/amplitude/AmplitudeCore-Swift/issues/140)) ([0c9e500](https://github.com/amplitude/AmplitudeCore-Swift/commit/0c9e500e2d3df41d95e8f3639607d990457da779))
* exclude the diagnostics session directory from backup ([#139](https://github.com/amplitude/AmplitudeCore-Swift/issues/139)) ([1c5c858](https://github.com/amplitude/AmplitudeCore-Swift/commit/1c5c8583bdf9183d02c64379e88aee0faa2842f1))

## [1.6.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.6.2...v1.6.3) (2026-12-10)


### Bug Fixes

* sanitize diagnostic errors without losing context ([#126](https://github.com/amplitude/AmplitudeCore-Swift/issues/126)) ([3f28093](https://github.com/amplitude/AmplitudeCore-Swift/commit/3f28093c06ae2cb687f60a6851f6150d64adaf1c))
* set the visionOS deployment target in release XCFrameworks ([#136](https://github.com/amplitude/AmplitudeCore-Swift/issues/136)) ([5bcc575](https://github.com/amplitude/AmplitudeCore-Swift/commit/5bcc575a3619d268ed7e7527bda27e78e23338a2)), closes [amplitude/swift-create-xcframework#12](https://github.com/amplitude/swift-create-xcframework/issues/12) [amplitude/swift-create-xcframework#13](https://github.com/amplitude/swift-create-xcframework/issues/13)


### Performance Improvements

* persist remote config throttle for 15 minutes ([#127](https://github.com/amplitude/AmplitudeCore-Swift/issues/127)) ([8ccfda6](https://github.com/amplitude/AmplitudeCore-Swift/commit/8ccfda6430d7893050abd20a6493fedf371a5203))

## [1.6.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.6.1...v1.6.2) (2026-12-03)


### Build System

* require Xcode 26 and Swift tools 6.2 ([#123](https://github.com/amplitude/AmplitudeCore-Swift/issues/123)) ([13adb11](https://github.com/amplitude/AmplitudeCore-Swift/commit/13adb116c3392446c582934835829783f73cbb9e))


### BREAKING CHANGES

* SwiftPM consumers require Swift tools 6.2 or later; the iOS and tvOS deployment minimums are now 12.0.

* ci: test two OS generations on macOS 15 and 26 runners

* ci: use preinstalled Apple platform components

* ci: install only missing Xcode 26 platforms

* ci: initialize simulator discovery after selecting Xcode

* ci: initialize simulators before platform downloads

## [1.6.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.6.0...v1.6.1) (2026-10-31)


### Bug Fixes

* restore initializers removed in 1.6.0 for binary compatibility ([#120](https://github.com/amplitude/AmplitudeCore-Swift/issues/120)) ([b259fb5](https://github.com/amplitude/AmplitudeCore-Swift/commit/b259fb5da3fc4c9de1a85b94ca9fe768fe441a36))

# [1.6.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.5.4...v1.6.0) (2026-10-30)


### Bug Fixes

* declare HttpClient concurrency availability ([#118](https://github.com/amplitude/AmplitudeCore-Swift/issues/118)) ([b4a9faf](https://github.com/amplitude/AmplitudeCore-Swift/commit/b4a9faf48f6f634995e281a9ff6f78998b40a53f))


### Features

* add shared async HTTP client interface ([#116](https://github.com/amplitude/AmplitudeCore-Swift/issues/116)) ([67ee4cb](https://github.com/amplitude/AmplitudeCore-Swift/commit/67ee4cb0ce1616640b70524c77fa31a03891d0d7))

## [1.5.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.5.3...v1.5.4) (2026-09-29)


### Bug Fixes

* preserve numeric types in JSONValue.from ([#106](https://github.com/amplitude/AmplitudeCore-Swift/issues/106)) ([7d06e43](https://github.com/amplitude/AmplitudeCore-Swift/commit/7d06e431f8883231874f2da1174991d7dff3c9e8))
* use config group vs specifying individual config keys ([#17](https://github.com/amplitude/AmplitudeCore-Swift/issues/17)) ([afcc126](https://github.com/amplitude/AmplitudeCore-Swift/commit/afcc126570afd47ba51a699f76dadcd30a64df84))

## [1.5.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.5.2...v1.5.3) (2026-09-28)


### Bug Fixes

* **crash-tracking:** stop overriding ignored signals and drop SIGPIPE ([#105](https://github.com/amplitude/AmplitudeCore-Swift/issues/105)) ([71375d6](https://github.com/amplitude/AmplitudeCore-Swift/commit/71375d654d7bbdc216bc179b192f0d3962c2a3b2))

## [1.5.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.5.1...v1.5.2) (2026-09-09)


### Bug Fixes

* avoid broken pipe when computing cache key ([#101](https://github.com/amplitude/AmplitudeCore-Swift/issues/101)) ([c47ec00](https://github.com/amplitude/AmplitudeCore-Swift/commit/c47ec00486e1c9334007c8605543c543a8eb47a2))
* use patched xcframework generator ([#100](https://github.com/amplitude/AmplitudeCore-Swift/issues/100)) ([ae3dfb7](https://github.com/amplitude/AmplitudeCore-Swift/commit/ae3dfb72eec421607f6c67d1e15399683dc0da93))

## [1.5.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.5.0...v1.5.1) (2026-08-28)


### Bug Fixes

* Empty commit to trigger a build ([4d97b08](https://github.com/amplitude/AmplitudeCore-Swift/commit/4d97b0826e8de31604463434bec534851c6a5843))

# [1.5.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.10...v1.5.0) (2026-08-24)


### Bug Fixes

* **diagnostics:** recover from a deleted storage directory ([#95](https://github.com/amplitude/AmplitudeCore-Swift/issues/95)) ([063d793](https://github.com/amplitude/AmplitudeCore-Swift/commit/063d7935f1396daad0e4e4bae697b1fa74b18602))


### Features

* add utilities for AnalyticsEvent encoding ([#96](https://github.com/amplitude/AmplitudeCore-Swift/issues/96)) ([1043795](https://github.com/amplitude/AmplitudeCore-Swift/commit/10437950c7dd2fc621e6bb2090eaf8182b0bad41))

## [1.4.10](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.9...v1.4.10) (2026-08-04)


### Bug Fixes

* tvOS should use cache directory for storage ([#92](https://github.com/amplitude/AmplitudeCore-Swift/issues/92)) ([663aae6](https://github.com/amplitude/AmplitudeCore-Swift/commit/663aae66ca83b341cd382edad7de008074c2e4e5))

## [1.4.9](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.8...v1.4.9) (2026-07-23)


### Bug Fixes

* **diagnostics:** tag sessions with app distribution environment ([#91](https://github.com/amplitude/AmplitudeCore-Swift/issues/91)) ([8c50e0a](https://github.com/amplitude/AmplitudeCore-Swift/commit/8c50e0abc08253195a1acebe6e03822f0dd6855b))

## [1.4.8](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.7...v1.4.8) (2026-07-07)


### Bug Fixes

* add Package@swift-6.4.swift to avoid deprecated platform constants on Xcode 27 ([#87](https://github.com/amplitude/AmplitudeCore-Swift/issues/87)) ([1765cd8](https://github.com/amplitude/AmplitudeCore-Swift/commit/1765cd8b8407e8fa64c5dbc54f73b0354dfcc7e5))

## [1.4.7](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.6...v1.4.7) (2026-06-17)


### Bug Fixes

* **internal:** make didLastRunCrash readable synchronously without a client ([#82](https://github.com/amplitude/AmplitudeCore-Swift/issues/82)) ([82582ad](https://github.com/amplitude/AmplitudeCore-Swift/commit/82582ad657776071a41c3779b80854b84ceb5564))
* waitForRemote subscribers should receive subsequent config updates ([#80](https://github.com/amplitude/AmplitudeCore-Swift/issues/80)) ([2a20692](https://github.com/amplitude/AmplitudeCore-Swift/commit/2a2069279313a57f0533e06fc1d2da3a73ba4d74))

## [1.4.6](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.5...v1.4.6) (2026-06-01)


### Bug Fixes

* remove Xcode toolchain rpath from xcframework that breaks app notarization ([#81](https://github.com/amplitude/AmplitudeCore-Swift/issues/81)) ([4541b8d](https://github.com/amplitude/AmplitudeCore-Swift/commit/4541b8d9e83a45520efa5a19fb7add59cd60bfeb))

## [1.4.5](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.4...v1.4.5) (2026-03-27)


### Bug Fixes

* add getTag and getTags to CoreDiagnostics ([#74](https://github.com/amplitude/AmplitudeCore-Swift/issues/74)) ([e6f09b1](https://github.com/amplitude/AmplitudeCore-Swift/commit/e6f09b1b8aaff0350ecf33e29b7f24e2b02503d1))

## [1.4.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.3...v1.4.4) (2026-03-20)


### Bug Fixes

* also treat 403s as bad API keys ([#67](https://github.com/amplitude/AmplitudeCore-Swift/issues/67)) ([f2ca713](https://github.com/amplitude/AmplitudeCore-Swift/commit/f2ca713acbf90928e18ebcc0be8aa68b6e245db1))
* prevent retries on invalid client state ([#66](https://github.com/amplitude/AmplitudeCore-Swift/issues/66)) ([563b4e2](https://github.com/amplitude/AmplitudeCore-Swift/commit/563b4e2b2c6b32da1bf80e187cdbc98658884823))
* resolve crash report race between multiple DiagnosticsClient instances ([#70](https://github.com/amplitude/AmplitudeCore-Swift/issues/70)) ([6878372](https://github.com/amplitude/AmplitudeCore-Swift/commit/68783723a6b30d13d17df2eb6e70a9d7be2e3ff8))

## [1.4.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.2...v1.4.3) (2026-02-19)


### Bug Fixes

* remove watchOS support from diagnostics crash tracking ([#62](https://github.com/amplitude/AmplitudeCore-Swift/issues/62)) ([9d99f1f](https://github.com/amplitude/AmplitudeCore-Swift/commit/9d99f1f8f891b4f697de1581b2b8115e8767c097))

## [1.4.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.1...v1.4.2) (2026-02-10)


### Bug Fixes

* restore deleted parameter to maintain api stability ([#60](https://github.com/amplitude/AmplitudeCore-Swift/issues/60)) ([8356c04](https://github.com/amplitude/AmplitudeCore-Swift/commit/8356c04fd3a82fc54187e4cb376d4a1568b87ef8))

## [1.4.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.4.0...v1.4.1) (2026-02-07)


### Bug Fixes

* crash while getting patform string ([#58](https://github.com/amplitude/AmplitudeCore-Swift/issues/58)) ([722cc8d](https://github.com/amplitude/AmplitudeCore-Swift/commit/722cc8d07943cd0c48c3e47b9dd919e8874fb601))
* diagnostics bugs ([#59](https://github.com/amplitude/AmplitudeCore-Swift/issues/59)) ([86daf83](https://github.com/amplitude/AmplitudeCore-Swift/commit/86daf8360f5d30b713e680e0ea9ac39010acf515))

# [1.4.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.3.4...v1.4.0) (2026-01-27)


### Features

* rename LogLevel -> AMPCoreLogLevel for ObjC ([#54](https://github.com/amplitude/AmplitudeCore-Swift/issues/54)) ([51fec1b](https://github.com/amplitude/AmplitudeCore-Swift/commit/51fec1bc078c3f556a753f14bd08330e58398580))

## [1.3.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.3.3...v1.3.4) (2026-01-23)


### Bug Fixes

* diagnostics event encoding ([#55](https://github.com/amplitude/AmplitudeCore-Swift/issues/55)) ([28cf1f5](https://github.com/amplitude/AmplitudeCore-Swift/commit/28cf1f540f3afe2d4944ae9536081fb29a415899))
* initialization conditions for crash tracking ([#56](https://github.com/amplitude/AmplitudeCore-Swift/issues/56)) ([55e8c2e](https://github.com/amplitude/AmplitudeCore-Swift/commit/55e8c2ef54e897ebfcba2fcb82e9209128ef3f04))

## [1.3.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.3.2...v1.3.3) (2026-01-20)


### Bug Fixes

* add fnv1a64String helper func ([#53](https://github.com/amplitude/AmplitudeCore-Swift/issues/53)) ([13ee92e](https://github.com/amplitude/AmplitudeCore-Swift/commit/13ee92ebcfb74c30cfd0e950e16b1fe088c8cebb))

## [1.3.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.3.1...v1.3.2) (2026-01-16)


### Bug Fixes

* remove an unexpected diagnostics basic tag ([#50](https://github.com/amplitude/AmplitudeCore-Swift/issues/50)) ([81d006d](https://github.com/amplitude/AmplitudeCore-Swift/commit/81d006d7b51ac7f955abd00c4be266b7bf3288b0))

## [1.3.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.3.0...v1.3.1) (2025-12-09)


### Bug Fixes

* release NoUIKit Framework ([719841e](https://github.com/amplitude/AmplitudeCore-Swift/commit/719841e0a37809832e7a470345325770c7f680d3))

# [1.3.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.2.4...v1.3.0) (2025-12-08)


### Features

* add diagnostics client ([#47](https://github.com/amplitude/AmplitudeCore-Swift/issues/47)) ([376ffb4](https://github.com/amplitude/AmplitudeCore-Swift/commit/376ffb4ec858c589f77496b3ce12a309e97441c5))

## [1.2.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.2.3...v1.2.4) (2025-11-04)


### Bug Fixes

* add onReset plugin lifecycle handler ([#46](https://github.com/amplitude/AmplitudeCore-Swift/issues/46)) ([c9e3d39](https://github.com/amplitude/AmplitudeCore-Swift/commit/c9e3d3904bcd93186039fb2746a6ac24151f9f25))

## [1.2.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.2.2...v1.2.3) (2025-09-29)


### Bug Fixes

* prevent fetchRemoteTask was called before _updateConfigs finished ([#44](https://github.com/amplitude/AmplitudeCore-Swift/issues/44)) ([07ff742](https://github.com/amplitude/AmplitudeCore-Swift/commit/07ff742a760a2d1a9be7ad0c16420033a4519e24))

## [1.2.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.2.1...v1.2.2) (2025-08-22)


### Bug Fixes

* avoid supported version deprecated warning ([#41](https://github.com/amplitude/AmplitudeCore-Swift/issues/41)) ([313a8e9](https://github.com/amplitude/AmplitudeCore-Swift/commit/313a8e985a9939d4cb2378259027d60b96781855))

## [1.2.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.2.0...v1.2.1) (2025-08-14)


### Bug Fixes

* fix remote config key for ananlytics sdk ([#37](https://github.com/amplitude/AmplitudeCore-Swift/issues/37)) ([48a8318](https://github.com/amplitude/AmplitudeCore-Swift/commit/48a8318eeb0afdf3290ddc231672baec27be4b2f))
* include dSYM file for release ([#38](https://github.com/amplitude/AmplitudeCore-Swift/issues/38)) ([606b3d8](https://github.com/amplitude/AmplitudeCore-Swift/commit/606b3d83beda762221b509326e13f3afb755f491))

# [1.2.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.1.0...v1.2.0) (2025-08-01)


### Bug Fixes

* fix crash on iOS 14 ([#36](https://github.com/amplitude/AmplitudeCore-Swift/issues/36)) ([fb07835](https://github.com/amplitude/AmplitudeCore-Swift/commit/fb078354b11bbfd9204d413ae3bf0a79c8963603))


### Features

* use new remote config url scheme ([#32](https://github.com/amplitude/AmplitudeCore-Swift/issues/32)) ([37c537c](https://github.com/amplitude/AmplitudeCore-Swift/commit/37c537c53b3d15cbd3d9b4c0cb067cbd078b1d4e))

# [1.1.0](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.14...v1.1.0) (2025-06-26)


### Features

* add interface for ui change notification ([#31](https://github.com/amplitude/AmplitudeCore-Swift/issues/31)) ([e778a22](https://github.com/amplitude/AmplitudeCore-Swift/commit/e778a220a44d319e81744ac6d7d436a9524aa39c))

## [1.0.14](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.13...v1.0.14) (2025-06-17)


### Bug Fixes

* strip nil values from returned remote config responses ([#30](https://github.com/amplitude/AmplitudeCore-Swift/issues/30)) ([813a589](https://github.com/amplitude/AmplitudeCore-Swift/commit/813a58966f2fdefabd427c68110f9cfecc633696))

## [1.0.13](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.12...v1.0.13) (2025-06-03)


### Bug Fixes

* compile with Xcode 16.1 ([#28](https://github.com/amplitude/AmplitudeCore-Swift/issues/28)) ([13828a5](https://github.com/amplitude/AmplitudeCore-Swift/commit/13828a54d759d49c4de22a38ffc3b7910a3c38dc))

## [1.0.12](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.11...v1.0.12) (2025-05-12)


### Bug Fixes

* add plugin lookup by type ([#27](https://github.com/amplitude/AmplitudeCore-Swift/issues/27)) ([3e66ac8](https://github.com/amplitude/AmplitudeCore-Swift/commit/3e66ac8ec20c9ba6d3c658ec137369988f565370))
* allow warnings for cocoapods release ([#24](https://github.com/amplitude/AmplitudeCore-Swift/issues/24)) ([9fc6431](https://github.com/amplitude/AmplitudeCore-Swift/commit/9fc64312f50878c7259f7191f4ed22ef8608408c))
* restore carthage json again ([#25](https://github.com/amplitude/AmplitudeCore-Swift/issues/25)) ([5612efd](https://github.com/amplitude/AmplitudeCore-Swift/commit/5612efd34f92b1eea15d3b718fddb89e749665c7))
* use better supported file handling for jq in release script ([#26](https://github.com/amplitude/AmplitudeCore-Swift/issues/26)) ([ca2b488](https://github.com/amplitude/AmplitudeCore-Swift/commit/ca2b48886aa471e350358781b078fbeed59d5d09))

## [1.0.11](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.10...v1.0.11) (2025-05-09)


### Bug Fixes

* create framework before pod validation ([#23](https://github.com/amplitude/AmplitudeCore-Swift/issues/23)) ([a252824](https://github.com/amplitude/AmplitudeCore-Swift/commit/a25282486f04926a34099ff3863e65849589a475))
* restore deleted carthage manifest ([#21](https://github.com/amplitude/AmplitudeCore-Swift/issues/21)) ([6a5b373](https://github.com/amplitude/AmplitudeCore-Swift/commit/6a5b373ee5b9293fc4ee244787c2d4d25547c7f2))
* use binary framework for cocoapods ([#22](https://github.com/amplitude/AmplitudeCore-Swift/issues/22)) ([4c2cdfa](https://github.com/amplitude/AmplitudeCore-Swift/commit/4c2cdfa30277e9f5d04b01b08b3690040229615b))

## [1.0.10](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.9...v1.0.10) (2025-05-02)


### Bug Fixes

* add jitter to remote config retries ([#20](https://github.com/amplitude/AmplitudeCore-Swift/issues/20)) ([d4c9760](https://github.com/amplitude/AmplitudeCore-Swift/commit/d4c97601a0a8410c42ffffb4174f5ef6d2e4c915))
* cancel in-progress requests when RemoteConfigClient is deallocated ([#19](https://github.com/amplitude/AmplitudeCore-Swift/issues/19)) ([281a6b6](https://github.com/amplitude/AmplitudeCore-Swift/commit/281a6b63274fcd2032a4d2b48cdc2ddd4ad116bb))

## [1.0.9](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.8...v1.0.9) (2025-04-25)


### Bug Fixes

* build for maccataylst ([#18](https://github.com/amplitude/AmplitudeCore-Swift/issues/18)) ([e5e12d1](https://github.com/amplitude/AmplitudeCore-Swift/commit/e5e12d1742daf0755ccd872d2dd83158a080e464))

## [1.0.8](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.7...v1.0.8) (2025-04-22)


### Bug Fixes

* carthage - properly escape release and commit correct file ([#16](https://github.com/amplitude/AmplitudeCore-Swift/issues/16)) ([38b4315](https://github.com/amplitude/AmplitudeCore-Swift/commit/38b43157323af8fee22814004aa92d1d7dea79ed))

## [1.0.7](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.6...v1.0.7) (2025-04-22)


### Bug Fixes

* add carthage support via binary format ([#15](https://github.com/amplitude/AmplitudeCore-Swift/issues/15)) ([9855d70](https://github.com/amplitude/AmplitudeCore-Swift/commit/9855d706478c1094ef53de118726ba05b147061f))

## [1.0.6](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.5...v1.0.6) (2025-04-16)


### Bug Fixes

* Empty Commit to Trigger a Build ([e4d7eac](https://github.com/amplitude/AmplitudeCore-Swift/commit/e4d7eaca621e739b1102a5429b5556c237638688))

## [1.0.5](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.4...v1.0.5) (2025-04-15)


### Bug Fixes

* add podspec ([#14](https://github.com/amplitude/AmplitudeCore-Swift/issues/14)) ([5d349a6](https://github.com/amplitude/AmplitudeCore-Swift/commit/5d349a6fa6e5782db151a3982639f7ef3a7309e1))

## [1.0.4](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.3...v1.0.4) (2025-04-15)


### Bug Fixes

* add sendable conformance to logger protocols ([#13](https://github.com/amplitude/AmplitudeCore-Swift/issues/13)) ([3300da8](https://github.com/amplitude/AmplitudeCore-Swift/commit/3300da8f34e15aca309a227612bbe9e0c7bcb68b))

## [1.0.3](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.2...v1.0.3) (2025-04-10)


### Bug Fixes

* generate objc modulemap ([#12](https://github.com/amplitude/AmplitudeCore-Swift/issues/12)) ([35f3a6b](https://github.com/amplitude/AmplitudeCore-Swift/commit/35f3a6b31ab0981fed0f679efd5dabb3cecf7538))

## [1.0.2](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.1...v1.0.2) (2025-04-09)


### Bug Fixes

* refactor plugins ([#5](https://github.com/amplitude/AmplitudeCore-Swift/issues/5)) ([e5c11bb](https://github.com/amplitude/AmplitudeCore-Swift/commit/e5c11bb9f2ab318c36faa321490a480ebdbab9b8))

## [1.0.1](https://github.com/amplitude/AmplitudeCore-Swift/compare/v1.0.0...v1.0.1) (2025-03-28)


### Bug Fixes

* add binary AmpitudeCoreFramework product ([#10](https://github.com/amplitude/AmplitudeCore-Swift/issues/10)) ([5683e0b](https://github.com/amplitude/AmplitudeCore-Swift/commit/5683e0b9f6cf24e492eac47d4562bd505aa34cc9))

# 1.0.0 (2025-03-25)


### Bug Fixes

* add privacy info ([#4](https://github.com/amplitude/AmplitudeCore-Swift/issues/4)) ([2aa6475](https://github.com/amplitude/AmplitudeCore-Swift/commit/2aa647584cc76dbb8104dc6028847272894f5ade))
* support xcode 15.2 compilation ([#9](https://github.com/amplitude/AmplitudeCore-Swift/issues/9)) ([68c31f8](https://github.com/amplitude/AmplitudeCore-Swift/commit/68c31f894e02006e258e4dd3ac431bae7c81936f))
