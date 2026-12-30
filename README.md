# List Git Branches Parameter · Agent 定制版

这个仓库不保存 upstream 完整源码，只维护：

- `patches/agent-support.patch`：让插件可以在指定 agent 节点或 label 上执行 `git ls-remote`。
- `upstream.env`：固定 upstream `0.0.13` 的 tag、commit 和源码包 SHA-256，以及定制版本号。
- `scripts/build.sh`：下载并校验 upstream 源码、应用补丁、运行测试并打包 HPI。
- `.github/workflows/build.yml`：在 GitHub Actions 中执行同一构建并上传产物。

当前基线：

```text
upstream tag:    list-git-branches-parameter-0.0.13
upstream commit: 70561f3e9eca160af3d8e7083eab319ffc196266
plugin version:  0.0.13.1-agent-2
Jenkins baseline: 2.346.3
```

## 本地构建

需要：

- JDK 11
- Maven 3.x
- Bash、curl、tar、patch

确认 Maven 使用 JDK 11：

```bash
java -version
mvn -version
```

如已安装 JDK 11 但不是默认 JDK，先设置 `JAVA_HOME`。例如 macOS Homebrew：

```bash
export JAVA_HOME="$(brew --prefix openjdk@11)/libexec/openjdk.jdk/Contents/Home"
```

执行：

```bash
./scripts/build.sh
```

脚本会运行全部测试，成功后生成：

```text
dist/list-git-branches-parameter-0.0.13.1-agent-2.hpi
```

下载的 upstream 源码和 Maven 输出位于 `.build/`，不会提交到仓库。

## 在 Jenkins 中安装

1. 打开 **Manage Jenkins → Plugins → Advanced settings**。
2. 在 **Upload Plugin** 区域选择 `dist/` 中的 HPI。
3. 点击 **Upload**，安装完成后按提示重启 Jenkins。
4. 在参数配置的 **Agent Node** 中选择或填写节点名/label；留空时继承全局默认，全局也为空时在 Jenkins built-in node（原 master）上执行。

## 全局 Agent Node

在 **Manage Jenkins → System → List Git Branches Parameter** 中设置 **Default Agent Node**，可让所有未单独指定节点的分支参数统一从该节点加载。

优先级如下：

1. 参数自身的 **Agent Node** 非空：使用参数配置。
2. 参数留空：使用全局 **Default Agent Node**。
3. 两者都为空：在 built-in node 上执行，行为与 upstream `0.0.13` 一致。

节点输入框是可输入的下拉框，会列出所有 agent 节点名和可用的 label，也可以继续手工输入。需要让某个作业忽略全局配置、强制在 built-in node 执行时，在参数的 **Agent Node** 中填写保留值 `(built-in)`。

如果明确配置的节点不存在或没有在线，分支列表会显示错误，不会自动回退到 built-in node。

## GitHub Actions

- 推送到 `main` / `master`、提交 PR 或手动运行 workflow 时，会构建并上传 HPI artifact。
- artifact 名称以 `list-git-branches-parameter-<commit-sha>` 开头，保留 30 天。
- 推送与 `PLUGIN_VERSION` 完全一致的 tag，例如：

  ```bash
  git tag v0.0.13.1-agent-2
  git push origin v0.0.13.1-agent-2
  ```

  构建成功后会创建 GitHub Release 并上传 HPI；若 Release 已存在，则覆盖上传同名资产。
- 其他 `v*` tag 会在构建阶段失败，避免发布文件名、MANIFEST 版本和 tag 不一致的产物。

## 更新 agent 补丁

先在完整的 upstream clone 中修改并测试，然后回到本仓库根目录重新导出补丁。`UPSTREAM_CLONE` 指向那份完整 clone：

```bash
UPSTREAM_CLONE=../list-git-branches-parameter-plugin
git -C "$UPSTREAM_CLONE" diff \
  --binary 70561f3e9eca160af3d8e7083eab319ffc196266..HEAD \
  -- pom.xml src/main src/test \
  > patches/agent-support.patch
```

不要把 `docs/`、CI 配置或本地计划文件带进这个补丁。导出后重新执行 `./scripts/build.sh`，确认补丁能干净应用且全部测试通过。

## 升级 upstream

1. 选择新的 upstream tag 和完整 commit。
2. 下载对应 commit 的源码包并计算 SHA-256：

   ```bash
   curl -fL "https://codeload.github.com/jenkinsci/list-git-branches-parameter-plugin/tar.gz/<commit>" \
     -o /tmp/upstream.tar.gz
   shasum -a 256 /tmp/upstream.tar.gz   # Linux 使用 sha256sum
   ```

3. 更新 `upstream.env` 中的 `UPSTREAM_TAG`、`UPSTREAM_COMMIT`、`UPSTREAM_SHA256`。
4. 重新生成或解决 `patches/agent-support.patch` 的冲突。
5. 检查 `PLUGIN_VERSION`：定制版本必须高于当时的 upstream 版本，避免 Jenkins 更新中心把 upstream 当成升级并覆盖定制插件。
6. 完整运行 `./scripts/build.sh`，并在测试 Jenkins 中验证节点选择、凭据和分支加载。
