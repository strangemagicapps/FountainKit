# Changelog

## [0.3.2](https://github.com/strangemagicapps/FountainKit/compare/0.3.1...0.3.2) (2026-12-21)


### Bug Fixes

* let an accessibility hit test find a margin mark's button ([#41](https://github.com/strangemagicapps/FountainKit/issues/41)) ([e36f0dc](https://github.com/strangemagicapps/FountainKit/commit/e36f0dc4d69ad0dce7989990686a2f67f931f995))

## [0.3.1](https://github.com/strangemagicapps/FountainKit/compare/0.3.0...0.3.1) (2026-12-21)


### Bug Fixes

* put each margin mark's accessibility button over its mark ([#39](https://github.com/strangemagicapps/FountainKit/issues/39)) ([483795a](https://github.com/strangemagicapps/FountainKit/commit/483795a1f1d1250e902081d0342cdad03dcf7a7a))

## [0.3.0](https://github.com/strangemagicapps/FountainKit/compare/0.2.1...0.3.0) (2026-12-21)


### Features

* let the host put marks in the editor's margin ([#37](https://github.com/strangemagicapps/FountainKit/issues/37)) ([e5815ff](https://github.com/strangemagicapps/FountainKit/commit/e5815ff4379f0026c85df657f9058507ed7e1a91))

## [0.2.1](https://github.com/strangemagicapps/FountainKit/compare/0.2.0...0.2.1) (2026-12-18)


### Bug Fixes

* find the title page after a byte-order mark ([#34](https://github.com/strangemagicapps/FountainKit/issues/34)) ([5d205c0](https://github.com/strangemagicapps/FountainKit/commit/5d205c0f21b7317f294434da7b53332de8b91ded))
* let the host break undo coalescing when it saves ([#36](https://github.com/strangemagicapps/FountainKit/issues/36)) ([4433180](https://github.com/strangemagicapps/FountainKit/commit/4433180747aa8a703a74539b256a2db658a3459a))

## [0.2.0](https://github.com/strangemagicapps/FountainKit/compare/0.1.1...0.2.0) (2026-12-18)


### ⚠ BREAKING CHANGES

* recognise Fountain notes as their own element, adding FountainElement.note ([#14](https://github.com/strangemagicapps/FountainKit/issues/14))
* remove the Defaults dependency from FountainUI; the host passes the editor font in ([#17](https://github.com/strangemagicapps/FountainKit/issues/17))
* require macOS 27 and add an element-type gutter to the editor ([#4](https://github.com/strangemagicapps/FountainKit/issues/4))

### Features

* accept square brackets as parenthetical and cue markers ([#12](https://github.com/strangemagicapps/FountainKit/issues/12)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* add a spoken-line highlight mode to the editor ([#1](https://github.com/strangemagicapps/FountainKit/issues/1)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* add display cues for non-verbal surtitle items ([#2](https://github.com/strangemagicapps/FountainKit/issues/2)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* add element-gutter label styles: text, icon, or both ([#16](https://github.com/strangemagicapps/FountainKit/issues/16)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* add FountainWriter and ParsedElement, with round-trip tests ([#18](https://github.com/strangemagicapps/FountainKit/issues/18)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* group parsed lines into speeches ([#13](https://github.com/strangemagicapps/FountainKit/issues/13)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* recognise Fountain notes as their own element, adding FountainElement.note ([#14](https://github.com/strangemagicapps/FountainKit/issues/14)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* remove the Defaults dependency from FountainUI; the host passes the editor font in ([#17](https://github.com/strangemagicapps/FountainKit/issues/17)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
* require macOS 27 and add an element-type gutter to the editor ([#4](https://github.com/strangemagicapps/FountainKit/issues/4)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))


### Bug Fixes

* stop FountainUI crashing when measuring the column width ([#22](https://github.com/strangemagicapps/FountainKit/issues/22)) ([e183544](https://github.com/strangemagicapps/FountainKit/commit/e18354473147ce6ac1d9f276700a7c58b2df05ad))
