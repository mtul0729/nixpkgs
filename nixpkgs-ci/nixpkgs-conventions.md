# nixpkgs 惯例

nixpkgs 要求什么、写在哪里、其中哪些由机器检查。这个文件是地图；上游才是疆域。两者冲突时，
上游赢，这个文件错。

fork 怎么把东西发给上游（PR、评论、issue、披露）是另一件事：
[`upstream.md`](./upstream.md)。

## 规则住在哪里

- `CONTRIBUTING.md` —— commit、分支、backport、PR、review，以及 automation/AI 政策。
- `pkgs/README.md` —— 打包：命名、版本、meta、fetcher、patch、测试、update script、移除。
  它还带着 reviewer 清单（更新是 `:1167`，新包是 `:1233`）。
- `pkgs/by-name/README.md` —— 住在 `pkgs/by-name/` 里意味着什么义务。
- `doc/stdenv/passthru.chapter.md` —— `passthru.updateScript` 和其他 passthru 钩子。
- `doc/hooks/` —— 每个 setup hook 已经提供哪些 phase。
- `doc/languages-frameworks/` —— 每个生态的惯例。
- `doc/contributing.md` —— review 与 PR 的惯例。
- `maintainers/README.md` —— maintainer 条目和团队。
- `.github/PULL_REQUEST_TEMPLATE.md` —— PR 正文的形状。

动手之前先读相关的那一份，不要等 reviewer 指出来才读。下面全部是那些文件的摘要，而摘要会过期。

## 一个软件包必须满足什么

标记：`[vet]` = nixpkgs-vet 会让 PR 失败，`[CI]` = 某个 workflow 会失败，
`[review]` = 得靠人抓。

- **路径与命名。** `pkgs/by-name/<两位小写前缀>/<attr-name>/package.nix`；目录名就是属性名。
  **不要**加进 `all-packages.nix`；拆出来的文件只能放它自己的目录里；只有顶层、能被
  `callPackage` 的包住在这里。`[vet]`
- **新包要设 `__structuredAttrs = true;` 和 `strictDeps = true;`。** `[vet]` —— 而且它一次
  只报一个，所以修好第一个不代表第二个不会来。有些 builder 已经设了 `strictDeps`
  （`buildRustPackage` 就是，所以 dashbeam 只报第一个就过了）；纯 `mkDerivation` 两个都不设。

  它们改了什么，免得这条规则变成照猫画虎：`__structuredAttrs` 把属性以 JSON 传给 builder，
  而不是摊平成环境变量，所以列表还是列表，带空格的值能活下来。`strictDeps` 让目标平台的依赖
  在构建时不可见；没有它它们就可见，这正是放错输入列表的工具能静默工作的原因，也是交叉构建会
  坏的原因。原生构建时两者默认都关（`make-derivation.nix:355`），所以打开它们可能弄坏一个
  已经依赖旧行为的包 —— 加上之后要重建，不要假设。
- **不许 import-from-derivation。** `[review]`，而且 `nixpkgs-review` 会静默丢掉这种包，
  所以失败看起来像成功。
- **构建时不许联网。** 一切都必须通过 nixpkgs 的 fetcher 到达。`[CI]`：sandbox 会让构建失败。
- **`meta` 要完整。** `description`、`license`、`maintainers`（新包必需）、`platforms`、
  有的话 `mainProgram`、不是从源码构建时 `sourceProvenance`。`[review]`
- **版本。** 以数字开头。没有 tag 可指：`<version>-unstable-YYYY-MM-DD`。`[review]`
- **源与哈希。** nixpkgs fetcher、`sha256`，GitHub 用完整 commit 哈希。`[review]`，另外哈希
  错了构建会失败。
- **Patch。** 上游可达的东西一律走 `fetchpatch2`；vendored 的 `.patch` 只用于 Nix 特有的修复，
  并在注释里说明。`[review]`
- **测试。** `passthru.tests`；库需要一个依赖它的包或一个最小测试。`[review]`
- **更新。** `passthru.updateScript`，否则机器人只能猜。`[review]`
- **格式。** nixfmt。`[CI]`（treefmt）。
- **移除。** 删掉目录和 `all-packages.nix` 条目，留一个带日期和原因的 `throw` 别名 ——
  而且不写 release note；别名就是那条 note。`[review]`
- **注释解释这个包，不解释规则。** 一条注释靠说明*这个*包为什么做不寻常的事来挣得位置：
  一个 patch、一个 flag、一个变通。 “新包必需，nixpkgs-vet 会检查”是规则 —— 它住在文档里，
  规则一变就过期，在 reviewer 眼里是噪音。复述代码的注释同理。`[review]`

## 一条 commit 和一个 PR 必须满足什么

- **Subject。** `<pkg>: <old> -> <new>` / `init at <version>` / `<what>`，结尾不加句号，
  body 写原因（bump 要写出两个版本并链接 changelog）。`[review]`
- **一条 commit 一个逻辑单元。** `maintainers: add <handle>` 是单独一条 commit，并且排在最前。
  `[review]`
- **Base 分支。** `master`，除非是大规模重建（500+ 次重建：考虑 `staging`；1000+：`staging`），
  或者它重建所有 NixOS 测试（`staging-nixos`）。backport 是合并之后的单独一步。`[CI]` 会
  标出重建规模；选择权在你。
- **PR 正文。** 用上游模板，如实勾选。`[review]`
- **Review。** 评论默认不阻塞；只有 *Request changes* 阻塞。每条建议在合并前要么应用，要么
  明确拒绝。`[review]` —— 这是合并闸门。
- **Maintainer 条目。** 添加它的 commit 必须 GPG 签名，`githubId` 必须和 handle 一致；
  GitHub 的 “Verified” 徽章不够。`[review]`

## 让我们多跑一轮的四件事

这四条都在上面的文件里，都是因为没读而漏掉的：

1. `cargo-tauri.hook` 已经会安装 bundle —— 手写 `installPhase` 意味着它自己的安装步骤被指向
   了错误的目录（`buildAndTestSubdir` 没设）。
2. nixpkgs 里没有别的包手工解包 `.deb`：70 个包用 `cargo-tauri`，0 个用 `dpkg-deb`。
   没人用过的技巧是一个诊断，不是一种技术。
3. 新的 by-name 包需要 `__structuredAttrs = true;` 和 `strictDeps = true;`。nixpkgs-vet 会
   说，但一次报一个。
4. 绕过构建的某个行为之前，先找上游已经提供的开关。`fcitx5-vinput` 把 sherpa-onnx 和
   onnxruntime 的库拷进 `$out`，因为它的 `VINPUT_RUNTIME_MODE` 默认是 `bundled`；同一个
   CMakeLists 里就声明了 `system`
   （`set_property(CACHE VINPUT_RUNTIME_MODE PROPERTY STRINGS system bundled)`）。我们却先
   装上再删掉。同一个文件还带着 `VINPUT_FETCH_CLI11` 和 `VINPUT_FETCH_NLOHMANN_JSON`，
   这就是用配置而不是打 patch 满足“构建时不联网”的方式。

这四条的通用形式：**读构建系统（`doc/hooks/`、上游的 CMake/Make 文件），grep `pkgs/by-name`
里的同类包，宣告一个包完成之前先看 by-name 列表** —— 在下结论说某件事不可能之前，或者在
认定“事后再删掉”是唯一办法之前。
