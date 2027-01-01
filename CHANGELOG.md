# Changelog

## [0.4.1](https://github.com/pdolega/shrike/compare/v0.4.0...v0.4.1) (2027-01-01)


### Performance Improvements

* draw only what is near the window of large blocks ([#36](https://github.com/pdolega/shrike/issues/36)) ([bbd07be](https://github.com/pdolega/shrike/commit/bbd07be196f6d64879a03410a983509ba10554d5))

## [0.4.0](https://github.com/pdolega/shrike/compare/v0.3.0...v0.4.0) (2026-12-31)


### Features

* add a command palette with Cmd+K ([#26](https://github.com/pdolega/shrike/issues/26)) ([1f248cc](https://github.com/pdolega/shrike/commit/1f248ccb189b49086208b80a52f78f2f0a441d8b))
* go back and forward through the places you jumped from ([#27](https://github.com/pdolega/shrike/issues/27)) ([0326f04](https://github.com/pdolega/shrike/commit/0326f041f39923495f8b8e84ffe548b7a94c301c))
* list the keyboard shortcuts on a page of their own ([#29](https://github.com/pdolega/shrike/issues/29)) ([58a5b3e](https://github.com/pdolega/shrike/commit/58a5b3e45d5735fc1444a773ad2f8080160700bb))


### Bug Fixes

* give the window the keyboard back after a file dialog ([#31](https://github.com/pdolega/shrike/issues/31)) ([a5959a4](https://github.com/pdolega/shrike/commit/a5959a49fc2f097e90ae7283d22e33e99e82dd97))


### Performance Improvements

* reduce memory footprint and speed up editing and viewing ([#28](https://github.com/pdolega/shrike/issues/28)) ([1b6b7c2](https://github.com/pdolega/shrike/commit/1b6b7c2bf1fc274330d7faa2f9557a15a3111260))

## [0.3.0](https://github.com/pdolega/shrike/compare/v0.2.0...v0.3.0) (2026-12-30)


### ⚠ BREAKING CHANGES

* the config file is `~/.config/shrike/config` now, or `$XDG_CONFIG_HOME/shrike/config`. The one of Barkdown is not read.

### Features

* add a scrollbar to long documents ([65bcd0b](https://github.com/pdolega/shrike/commit/65bcd0b252aff9de105a5b9f2f4d94a3110a0b2f))
* add About Shrike to the application menu, with build details ([#6](https://github.com/pdolega/shrike/issues/6)) ([96cb510](https://github.com/pdolega/shrike/commit/96cb51081a46c091f2370a7cf0170ad88f76fabc))
* colour Swift, Kotlin, TOML and YAML, with Blood 0.0.25 ([#22](https://github.com/pdolega/shrike/issues/22)) ([bc3922f](https://github.com/pdolega/shrike/commit/bc3922fa0d9c28bbc0d93a1f332277ceaf90bf29))
* format word counts with system number separators ([#7](https://github.com/pdolega/shrike/issues/7)) ([08d6445](https://github.com/pdolega/shrike/commit/08d6445c13e97910c9f0b32fbb2538bfd4263e40))
* hide the scrollbar while the page is at rest ([f7a53ff](https://github.com/pdolega/shrike/commit/f7a53ff19626548dd3efeba14ebd58068f2cfd61))
* jump to a heading of the file with Cmd+Shift+O ([#17](https://github.com/pdolega/shrike/issues/17)) ([52b2fac](https://github.com/pdolega/shrike/commit/52b2fac81214df199611b784fd7559f84499199c))
* open and reload the config file from the app menu ([#8](https://github.com/pdolega/shrike/issues/8)) ([f0114d9](https://github.com/pdolega/shrike/commit/f0114d90c4b2d95b92caf9676ad802d384369254))
* select up to a Shift+click, from the last click or where the selection began ([#14](https://github.com/pdolega/shrike/issues/14)) ([16b11bc](https://github.com/pdolega/shrike/commit/16b11bc437693178d8c70f1847b12cbda409522a))
* show the painting behind the icon in About ([#16](https://github.com/pdolega/shrike/issues/16)) ([65e415d](https://github.com/pdolega/shrike/commit/65e415dd308413fb28e03174d37cd1da0e20d747))


### Bug Fixes

* ask what lies on top before the scrollbar takes the pointer ([e006f9b](https://github.com/pdolega/shrike/commit/e006f9b49a9090ab606419ec3aa028bbe7a22da3))
* end a scrollbar drag also when the resize comes with the press ([d2fbc41](https://github.com/pdolega/shrike/commit/d2fbc415d0211dba76005a0b9d93cf5cee177cf0))
* end the undo step also when nothing was open to type in ([481b199](https://github.com/pdolega/shrike/commit/481b199e97674e1e84897db2df92619731a85c18))
* fill the page at once when the window grows ([#15](https://github.com/pdolega/shrike/issues/15)) ([fefeb6c](https://github.com/pdolega/shrike/commit/fefeb6cbe8998573888cd6390d26ee5539293604))
* have a press on the scrollbar leave the keyboard alone ([bc88c1a](https://github.com/pdolega/shrike/commit/bc88c1a0d2a7076b91a330124299ac078a6cdfb6))
* have the held thumb stand for one place on the page ([0011e00](https://github.com/pdolega/shrike/commit/0011e0046d713bd0dade7f6565dac8ebe403828f))
* keep both ends of the page in reach of a held thumb ([c4c0bd1](https://github.com/pdolega/shrike/commit/c4c0bd17978e9cb8074f9ee0008d85078f5e09a0))
* keep the hidden scrollbar hidden when the page is painted ([07aab91](https://github.com/pdolega/shrike/commit/07aab91be29b07911e14ea0ad0c257827c4c91a1))
* keep the keyboard where it is on any press on the scrollbar ([95d8d25](https://github.com/pdolega/shrike/commit/95d8d2555512590feb55eac2411dc2d707215d86))
* keep the page and the held scrollbar thumb steady ([d33945c](https://github.com/pdolega/shrike/commit/d33945c1c9dc5535f99d85319a0239a13020f62f))
* scroll on while a selection is dragged past the edge when editing ([#10](https://github.com/pdolega/shrike/issues/10)) ([8c41bb8](https://github.com/pdolega/shrike/commit/8c41bb87b967956e4842ce6ba3b99b4d318e3c94))


### Performance Improvements

* count a retry that takes in the next place as one, too ([2437782](https://github.com/pdolega/shrike/commit/24377823755de5a7dde9ff81cfaebf1cf40232d8))
* count all that is looked at for definitions, and retries up front ([883cfce](https://github.com/pdolega/shrike/commit/883cfce620d4cf12fcbb7ee06647ff670839120f))
* count what may link to a definition that changes ([223e959](https://github.com/pdolega/shrike/commit/223e95905afea294572a139833a02cd7880e5508))
* do not read all that is left as one for only a few places ([c55ff19](https://github.com/pdolega/shrike/commit/c55ff19789abfee33937ff550165ab5cd01d52cc))
* do not throw away costly text for a retry that adds little ([56fe862](https://github.com/pdolega/shrike/commit/56fe86252fd716793814711a7d786e4d275d4f66))
* end the scrollbar's animation once it is drawn ([c7b591e](https://github.com/pdolega/shrike/commit/c7b591e3825a6a8c09ef2d77cb714a24154f697f))
* keep large files small in memory ([#3](https://github.com/pdolega/shrike/issues/3)) ([af4fdfd](https://github.com/pdolega/shrike/commit/af4fdfd257661e79934a3eeb89034c0f0de017c0))
* keep the app quick while everything is selected ([#4](https://github.com/pdolega/shrike/issues/4)) ([99884b1](https://github.com/pdolega/shrike/commit/99884b14c2cd02193ba8f664d036935637f957ea))
* look for links once, not in every block ([c579104](https://github.com/pdolega/shrike/commit/c57910443c446b533a4d8e4877be9cc1cf338f3a))
* look up only the names used near the places that change ([374b42a](https://github.com/pdolega/shrike/commit/374b42a8030becdbb4f98d52c75dbb9d4f42426a))
* never throw away what was read for the places above ([55beb86](https://github.com/pdolega/shrike/commit/55beb86d58a60d2a9950be459bf62a7cb9caa40e))
* parse only the blocks around an edit ([a5e345d](https://github.com/pdolega/shrike/commit/a5e345d47ec87f655da1ddbb25fe2ac474b53650))
* read places near a changed definition one by one again ([83e07ce](https://github.com/pdolega/shrike/commit/83e07ce1f908a7f273684467307f66ccce9c0d4c))
* refresh ME-121 on the upstream 0.2.0 base ([35584d8](https://github.com/pdolega/shrike/commit/35584d87bbd85a9b5260a23c9c241bf5c4ea35ed))
* see up front that definitions change along with places far away ([52b52ac](https://github.com/pdolega/shrike/commit/52b52acd586d40138fae31a6cda9c8d9504af580))
* tell what a parse costs from the blocks, not from how long they are ([63c472c](https://github.com/pdolega/shrike/commit/63c472c2565d4453d8e3561aaab7cdb8e1b06e22))
* tell what is read again from the blocks, not from how long it is ([0ab80df](https://github.com/pdolega/shrike/commit/0ab80df93b820d33ce19ae2977bba97500531ab6))
* weigh what links to a definition along with what is read anyway ([b4fa1a8](https://github.com/pdolega/shrike/commit/b4fa1a88eb786eecf262e93639922736e30deaab))

## [0.2.0](https://github.com/mostr/barkdown/compare/v0.1.0...v0.2.0) (2026-12-29)


### ⚠ BREAKING CHANGES

* double-click to write while reading, Esc to go back ([#19](https://github.com/mostr/barkdown/issues/19))
* without a `mode` line in the config, opened files start in reading mode. `mode = edit` brings the old way back.

### Features

* double-click to write while reading, Esc to go back ([#19](https://github.com/mostr/barkdown/issues/19)) ([3c9665e](https://github.com/mostr/barkdown/commit/3c9665e07845a752d41ff73c5ae8b19eb4093c0e))
* draw Mermaid diagrams ([863dbb9](https://github.com/mostr/barkdown/commit/863dbb985f27472d7a9e71044b17ba4f6b6bd19f))
* give code blocks a language and colour their code ([#12](https://github.com/mostr/barkdown/issues/12)) ([c4960f3](https://github.com/mostr/barkdown/commit/c4960f38be60e4795da738aba6e0088fcde1d147))
* open blank pages ready to write and files ready to read ([#9](https://github.com/mostr/barkdown/issues/9)) ([19023ce](https://github.com/mostr/barkdown/commit/19023ceed3141b2cfeb7fe6ccea06f4e0d07476a)), refs [#6](https://github.com/mostr/barkdown/issues/6)


### Bug Fixes

* close a code block only with a fence as long as its opening one ([#16](https://github.com/mostr/barkdown/issues/16)) ([a2777a3](https://github.com/mostr/barkdown/commit/a2777a37b2f79d85e8a7730a6ced952a9a8c927c)), refs [#13](https://github.com/mostr/barkdown/issues/13)
* leave an unclosed code block alone when it is clicked ([#15](https://github.com/mostr/barkdown/issues/15)) ([733ca25](https://github.com/mostr/barkdown/commit/733ca252eb308ba2023871cacbfa908713ac6d7a)), refs [#14](https://github.com/mostr/barkdown/issues/14)


### Performance Improvements

* draw only the blocks near the visible part of the page ([#11](https://github.com/mostr/barkdown/issues/11)) ([15d3e65](https://github.com/mostr/barkdown/commit/15d3e652d094848dd8850e16e9883056d29b7757))
* read only the text around an edit again ([#18](https://github.com/mostr/barkdown/issues/18)) ([4d86603](https://github.com/mostr/barkdown/commit/4d866036ce2b946f341d438b1a0b67073cc0ae11)), refs [#17](https://github.com/mostr/barkdown/issues/17)
