#!/bin/bash
# Standalone public installer. Keep compatible with macOS Bash 3.2.
set -euo pipefail
unset CDPATH
umask 077

fail() { printf 'MyStable: %s\n' "$*" >&2; exit 1; }

download() {
    curl -qfsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 \
        --max-time 300 --retry 3 -o "$2" "$1"
}

# Keep the manifest and its signature for ms update. macOS has no tool that
# can check Ed25519, so ms verifies them and passes the manifest back in.
save_manifest() {
    local status=0
    cp "$stage/checksums.txt" "$save/checksums.txt"
    download "$1/checksums.txt.sig" "$save/checksums.txt.sig" || status=$?
    # HTTP errors mean no signature was published. ms decides what that allows.
    (( status == 0 || status == 22 )) || fail '签名下载失败。'
}

# Read the tag from the matching checksum so a concurrent release cannot
# change the version we download. No GitHub token, jq or Go required.
fetch_release() {
    local base=https://github.com/3Craft/MyStable-releases/releases
    local asset digest actual member
    local manifest=latest/download
    if [[ -n "$pinned" ]]; then manifest="download/$pinned"; fi
    if [[ -n "$verified" ]]; then
        cp "$verified" "$stage/checksums.txt"
    else
        download "$base/$manifest/checksums.txt" "$stage/checksums.txt"
    fi
    asset=$(awk -v platform="$platform" '
        NF == 2 && $2 ~ ("^mystable-v[0-9]+[.][0-9]+[.][0-9]+-" platform "[.]tar[.]gz$") {print $2}
    ' "$stage/checksums.txt")
    [[ -n "$asset" && "$asset" != *$'\n'* ]] || fail "找不到唯一的 $platform 稳定版。"
    digest=$(awk -v file="$asset" '$2 == file {print $1}' "$stage/checksums.txt")
    [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || fail '校验清单格式错误。'
    version=${asset#mystable-}
    version=${version%%-*}
    [[ -z "$pinned" || "$version" == "$pinned" ]] || fail '校验清单和指定版本不匹配。'
    if (( check )); then
        [[ -z "$save" ]] || save_manifest "$base/download/$version"
        printf '%s\n' "$version"
        return 0
    fi
    printf '下载 MyStable %s (%s)\n' "$version" "$platform"
    download "$base/download/$version/$asset" "$stage/release.tar.gz"
    if command -v sha256sum >/dev/null; then
        actual=$(sha256sum < "$stage/release.tar.gz")
    else
        actual=$(shasum -a 256 < "$stage/release.tar.gz")
    fi
    [[ "${actual%% *}" == "$digest" ]] || fail 'SHA-256 校验失败，已停止安装。'

    mkdir "$stage/client"
    # Write only named members as regular files, ignoring paths and permissions.
    for member in ms codex THIRD_PARTY_NOTICES.txt; do
        tar -xzOf "$stage/release.tar.gz" "$member" > "$stage/client/$member"
        [[ -s "$stage/client/$member" ]] || fail "发行包缺少 ${member}。"
    done
    chmod 755 "$stage/client/ms" "$stage/client/codex"
    verify_client "$stage/client"
    printf 'SHA-256 校验通过，客户端和转发器均为 %s。\n' "$version"
}

verify_client() {
    local client_info shim_info
    client_info=$("$1/ms" --version)
    shim_info=$(HOME="$stage" MYSTABLE_LEGACY=0 MYSTABLE_PROFILE=default "$1/codex" --mystable-version)
    [[ "$client_info" == "ms $version "* && "$shim_info" == "codex shim: mystable-codex $version "* ]] ||
        fail '客户端或转发器版本与发行包不符。'
}

# mv must replace the symlink itself on both BSD and GNU systems.
switch_link() {
    ln -s "$2" "$stage/$1"
    if [[ "$os" == darwin ]]; then
        mv -fh "$stage/$1" "$root/$1"
    else
        mv -fT "$stage/$1" "$root/$1"
    fi
}

check_link() {
    if [[ -L "$1" ]]; then
        [[ "$(readlink "$1")" == "$2" ]] && return
    elif [[ ! -e "$1" ]]; then
        return
    fi
    fail "已有其他程序或链接，保留原文件 $1"
}

install_client() {
    local dest member entry=ms
    local files=(ms codex THIRD_PARTY_NOTICES.txt)
    # On macOS os.Executable preserves the path used to invoke ms. Run it
    # beside its own codex so "ms version" cannot report a different shim.
    if [[ "$os" == darwin ]]; then
        entry=launch-ms
        files+=("$entry")
    fi
    check_link "$bin/ms" "$root/current/$entry"
    check_link "$bin/ms-codex" "$root/current/codex"
    local link target current='' previous=''
    for link in current previous; do
        if [[ -L "$root/$link" ]]; then
            target=$(readlink "$root/$link")
            [[ "$target" =~ ^v[0-9]+\.[0-9]+\.[0-9]+-(darwin|linux)-(amd64|arm64)$ ]] ||
                fail "无法识别 $root/$link 的目标。"
            if [[ "$link" == current ]]; then current=$target; else previous=$target; fi
        elif [[ -e "$root/$link" ]]; then
            fail "保留已有目录或文件 $root/$link"
        fi
    done
    if (( rollback )); then
        [[ -n "$current" && "$previous" == *-"$platform" ]] || fail '没有适用的上一版本。'
        version=${previous%%-*}
        dest="$root/$previous"
        [[ -d "$dest" && ! -L "$dest" ]] || fail '上一版本目录不可用。'
        for member in "${files[@]}"; do
            [[ -f "$dest/$member" && ! -L "$dest/$member" ]] || fail "上一版本文件异常 $member"
        done
        [[ -x "$dest/$entry" ]] || fail "请检查 $dest 的执行权限。"
        verify_client "$dest"
    else
        fetch_release
        if [[ "$os" == darwin ]]; then
            printf '#!/bin/bash\nexec %q "$@"\n' "$root/current/ms" > "$stage/client/$entry"
            chmod 755 "$stage/client/$entry"
        fi
        dest="$root/$version-$platform"
        if [[ -e "$dest" || -L "$dest" ]]; then
            [[ -d "$dest" && ! -L "$dest" ]] || fail "安装路径冲突 $dest"
            for member in "${files[@]}"; do
                [[ -f "$dest/$member" && ! -L "$dest/$member" ]] &&
                    cmp -s "$stage/client/$member" "$dest/$member" || fail "已有文件与发行包不符 $dest/$member"
            done
            [[ -x "$dest/ms" && -x "$dest/codex" && -x "$dest/$entry" ]] || fail "请检查 $dest 的执行权限。"
        else
            mv "$stage/client" "$dest"
        fi
    fi
    if [[ -n "$current" && "$current" != "$version-$platform" ]]; then
        switch_link previous "$current"
    fi
    switch_link current "$version-$platform"
    [[ -L "$bin/ms" ]] || ln -s "$root/current/$entry" "$bin/ms"
    [[ -L "$bin/ms-codex" ]] || ln -s "$root/current/codex" "$bin/ms-codex"
    printf '当前版本 %s\n' "$version"
    printf '客户端已安装到 %s/ms\n桌面应用的 Codex 路径为 %s/ms-codex\n' "$bin" "$bin"
}

add_path() {
    local rc line file now='export PATH="$PATH:$HOME/.local/bin"'
    case ":${PATH-}:" in *":$bin:"*) return ;; esac
    line='case ":${PATH-}:" in *":$HOME/.local/bin:"*) ;; *) export PATH="${PATH:+$PATH:}$HOME/.local/bin" ;; esac'
    local shell=${SHELL:-}
    case "${shell##*/}" in
        zsh) rc="${ZDOTDIR:-$HOME}/.zshrc" ;;
        bash)
            rc="$HOME/.bashrc"
            if [[ "$os" == darwin ]]; then
                rc="$HOME/.bash_profile"
                for file in .bash_profile .bash_login .profile; do
                    if [[ -f "$HOME/$file" ]]; then rc="$HOME/$file"; break; fi
                done
            fi ;;
        fish)
            rc="${XDG_CONFIG_HOME:-$HOME/.config}/fish/conf.d/mystable.fish"
            now='set -gx PATH $PATH "$HOME/.local/bin"'
            line="contains -- \"\$HOME/.local/bin\" \$PATH; or $now" ;;
        *) printf '请手动将 %s 添加到 PATH。\n' "$bin"; return ;;
    esac
    printf '当前终端可执行 %s\n' "$now"
    if [[ -L "$rc" || ( -e "$rc" && ! -f "$rc" ) ]]; then
        printf '保留已有路径 %s，请手动配置 PATH。\n' "$rc"
        return
    fi
    if [[ -f "$rc" ]] && grep -Fqx "$line" "$rc"; then return; fi
    mkdir -p "$(dirname "$rc")"
    printf '\n# MyStable CLI\n%s\n' "$line" >> "$rc"
    printf '已更新 %s，打开新终端即可生效。\n' "$rc"
}

desktop_hint() {
    local app found=''
    for app in Orca 'T3 Code' 'T3 Code (Beta)' Paseo; do
        if [[ -d "/Applications/$app.app" || -d "$HOME/Applications/$app.app" ]]; then
            found="${found:+${found}、}$app"
        fi
    done
    if [[ -n "$found" ]]; then
        printf '检测到 %s。如需接入，请将应用的 Codex 可执行文件设为 %s/ms-codex。\n' "$found" "$bin"
    fi
}

setup_server() {
    local choice=1 available=0
    local flags=()
    if "$bin/ms" help join >/dev/null 2>&1; then available=1; fi
    if [[ -z "$host" ]]; then
        if (( available )); then
            printf '\n1) 申请设备接入，等待管理员批准\n2) 使用已有邀请码配对\n3) 稍后设置\n选择 [1] '
            IFS= read -r choice || return 0
            choice=${choice:-1}
        else
            printf '\n此版本尚不支持设备申请。\n2) 使用已有邀请码配对\n3) 稍后设置\n选择 [3] '
            IFS= read -r choice || return 0
            choice=${choice:-3}
        fi
        case "$choice" in
            1|2) ;;
            3) return 0 ;;
            *) fail '选项无效，客户端已安装。' ;;
        esac
        printf 'MyStable Server 主机名或 IP（例如 mini.local） '
        IFS= read -r host || return 0
    fi
    [[ -n "$host" && "$host" != -* && "$host" != */* ]] || fail '需要主机名或 IP，请省略协议和路径。'
    if [[ -z "$profile" ]]; then
        if [[ -e "$HOME/.mystable/current" || -n "${MYSTABLE_PROFILE:-}" ]]; then
            [[ -t 0 ]] || fail '已有配置，请使用 --profile 指定配置名。'
            printf '已有配置，请输入配置名（留空取消） '
            IFS= read -r profile || return 0
            [[ -n "$profile" ]] || return 0
        else
            profile=default
        fi
    fi
    [[ "$profile" =~ ^[a-z0-9_][a-z0-9_-]{0,39}$ ]] || fail '配置名无效。'
    unset MYSTABLE_SERVER MYSTABLE_HTTP MYSTABLE_LEGACY MYSTABLE_INVITE
    [[ -z "$fingerprint" ]] || flags+=(--fingerprint "$fingerprint")
    [[ -z "$https" ]] || flags+=(--http "$https")
    if (( file_key )); then flags+=(--file-key); fi
    if [[ "$choice" == 1 ]]; then
        (( available )) || fail '当前稳定版暂不支持设备申请，请升级客户端或使用 ms login HOST。'
        if (( no_wait )); then flags+=(--no-wait); fi
        printf '请核对管理员提供的 CA 指纹。等待期间可退出，稍后执行 ms --profile %s status 继续。\n' "$profile"
        "$bin/ms" --profile "$profile" join "$host" ${flags[@]+"${flags[@]}"}
    else
        "$bin/ms" --profile "$profile" login "$host" ${flags[@]+"${flags[@]}"}
    fi
}

main() {
    local os arch platform bin root version existing arg
    local check=0 rollback=0 pinned=''
    local save='' verified=''
    local setup=1 path=1 file_key=0 no_wait=0 host='' fingerprint='' profile='' https=''
    while (( $# )); do
        case "$1" in
            --no-setup) setup=0 ;;
            --no-path) path=0 ;;
            --check) check=1 ;;
            --rollback) rollback=1; path=0; setup=0 ;;
            --no-wait) no_wait=1 ;;
            --file-key) file_key=1 ;;
            --server|--fingerprint|--profile|--http|--version|--save-manifest|--manifest)
                [[ -n "${2:-}" && "$2" != -* ]] || fail "$1 需要参数"
                case "$1" in
                    --server) host=$2 ;;
                    --version) pinned=$2 ;;
                    --save-manifest) save=$2 ;;
                    --manifest) verified=$2 ;;
                    --fingerprint) fingerprint=$2 ;;
                    --profile) profile=$2 ;;
                    --http) https=$2 ;;
                esac
                shift ;;
            --help|-h) printf 'bash install-client.sh [--check | --rollback | --version vX.Y.Z] [--no-path] [--no-setup | --server HOST [--http ADDR] [--profile NAME] [--fingerprint HEX] [--no-wait] [--file-key]]\n'; return ;;
            *) fail "不支持的选项 $1" ;;
        esac
        shift
    done
    [[ -z "$pinned" || "$pinned" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail '需要稳定版本号，例如 v0.2.1。'
    if (( rollback )) && [[ -n "$pinned" || "$check" == 1 ]]; then fail '回滚不能指定版本或检查更新。'; fi
    if [[ -n "$save" && "$check" == 0 ]] || [[ -n "$verified" && -z "$pinned" ]]; then fail '清单参数仅供 ms update 使用。'; fi
    [[ -z "$host" || "$setup" == 1 ]] || fail '--server 与 --no-setup 不能同时使用。'
    [[ "$HOME" == /* && "$HOME" != / && "$HOME" != *:* ]] || fail '请检查 HOME。'
    case "$(uname -s)" in Darwin) os=darwin ;; Linux) os=linux ;; *) fail '仅支持 macOS 和 Linux。' ;; esac
    case "$(uname -m)" in arm64|aarch64) arch=arm64 ;; x86_64|amd64) arch=amd64 ;; *) fail '仅支持 arm64 和 amd64。' ;; esac
    platform="$os-$arch"
    bin="$HOME/.local/bin"
    root="$HOME/.local/lib/mystable"
    if (( check )); then
        stage=$(mktemp -d "${TMPDIR:-/tmp}/mystable.XXXXXXXX")
        trap 'rm -rf -- "$stage"' EXIT
        fetch_release
        return
    fi
    mkdir -p "$root" "$bin"
    # A killed installer cannot remove its staging folder. Another one may
    # still be working in a recent folder, so only clear those a day old.
    find "$root" -maxdepth 1 -type d -name '.install.????????' -mmin +1440 -exec rm -rf -- {} + || true
    stage=$(mktemp -d "$root/.install.XXXXXXXX")
    trap 'rm -rf -- "$stage"' EXIT
    install_client
    if (( path )); then add_path; fi
    for arg in ms ms-codex; do
        existing=$(command -v "$arg" || true)
        if [[ -n "$existing" && ! "$existing" -ef "$bin/$arg" ]]; then
            printf 'PATH 中有同名命令 %s，请使用 %s/%s。\n' "$existing" "$bin" "$arg"
        fi
    done
    if (( setup )) && [[ "$os" == darwin ]]; then desktop_hint; fi
    if (( setup )) && ( : </dev/tty ) 2>/dev/null; then
        setup_server </dev/tty
    elif [[ -n "$host" ]]; then
        setup_server </dev/null
    elif "$bin/ms" help join >/dev/null 2>&1; then
        printf '稍后可执行 ms join HOST 申请设备接入。\n'
    else
        printf '稍后可执行 ms login HOST 使用邀请码配对。\n'
    fi
}

main "$@"
