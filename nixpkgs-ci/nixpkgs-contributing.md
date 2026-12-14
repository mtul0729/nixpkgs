# nixpkgs 贡献规则

这个文件只做导航：nixpkgs 规定什么、完整论证和例外在哪里。每条判断只留一句原因，具体机制
不在这里展开；与上游冲突时以上游为准。

fork 怎么把东西发给上游（PR、评论、issue、披露）是另一件事：
[`community.md`](./community.md)。

## 规则住在哪里

- [`CONTRIBUTING.md`](../CONTRIBUTING.md) —— commit、分支、backport、PR、review，以及
  automation/AI 政策。
- [`pkgs/README.md`](../pkgs/README.md) —— 打包：命名、版本、meta、fetcher、patch、测试、
  update script、移除，以及 reviewer 清单。
- [`pkgs/by-name/README.md`](../pkgs/by-name/README.md) —— 住在 `pkgs/by-name/` 里意味着什么
  义务。
- [`doc/stdenv/passthru.chapter.md`](../doc/stdenv/passthru.chapter.md) ——
  `passthru.updateScript` 和其他 passthru 钩子。
- [`doc/hooks/`](../doc/hooks/) —— 每个 setup hook 已经提供哪些 phase。
- [`doc/languages-frameworks/`](../doc/languages-frameworks/) —— 每个生态的惯例。
- [`doc/contributing.md`](../doc/contributing.md) —— review 与 PR 的惯例。
- [`maintainers/README.md`](../maintainers/README.md) —— maintainer 条目和团队。
- [`.github/PULL_REQUEST_TEMPLATE.md`](../.github/PULL_REQUEST_TEMPLATE.md) —— PR 正文的形状。

动手之前先读相关的那一份，不要等 reviewer 指出来才读。本文件只保留常用入口和容易漏掉的判断。

## 写包时的几个判断

- **求值阶段是否触发了构建？** Nixpkgs 不允许包定义依赖构建结果（IFD）；源码和补丁用带哈希
  的 fetcher 声明，使包集求值不等待构建、构建也能在无网络沙箱中重放。入口是
  `pkgs/README.md` 的 Import From Derivation、Sources 和 Patches。
- **已有机制能否解决？** 先查 hook/框架的文档和实现、上游 CMake/Make 等构建选项，再 grep
  `pkgs/by-name/` 中的同类包。确认不适用后才写 workaround，并说明这个包为什么需要例外。
  入口是 `doc/hooks/`、`doc/languages-frameworks/` 和上游源文件。
- **是否在制造新的 derivation？** 默认能构建就保留默认选项；不要用 `overrideAttrs` 或
  `overridePythonAttrs` 藏一个变体。derivation 一不同，缓存和维护都会分叉。入口是
  `pkgs/README.md` 和 [`AGENTS.md`](../AGENTS.md)。
- **依赖和参数是否表达准确？** 新包设置 `__structuredAttrs = true;` 和
  `strictDeps = true;`；它们分别避免参数被 shell 摊平、依赖被错误的输入列表遮住。入口是
  `pkgs/by-name/README.md`。
- **包定义是否足够完整？** 按 `pkgs/README.md` 核对位置与命名、版本、元数据、测试、更新
  脚本、格式和移除。注释只说明这个包的例外；公共规则住在上游文档里。

## 改动和审查

这里的 commit 和 PR 规则是向上游提交时使用的；fork 自己的分支方式见
[`AGENTS.md`](../AGENTS.md) 和 [`branches.md`](./branches.md)。

- **Commit message。** Subject 写出包或改动的结果，body 写原因；版本升级要列出两个版本并
  链接 changelog。
- **一个逻辑单元一条 commit。** `maintainers: add <handle>` 单独提交并排在最前。
- **Base 分支。** 默认是 `master`；大规模重建按 `CONTRIBUTING.md` 的阈值改用 `staging`，
  重建所有 NixOS 测试时用 `staging-nixos`。backport 在合并后单独进行。
- **PR 与 review。** 使用上游模板并如实填写。普通评论不阻塞，只有 *Request changes* 阻塞；
  每条建议在合并前要么采纳，要么说明不采纳的理由。
- **Maintainer 条目。** 添加它的 commit 必须由该 maintainer 声明的 GPG key 签名，
  `githubId` 也必须和 handle 一致。
