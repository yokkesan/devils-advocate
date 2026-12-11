#!/bin/sh
set -eu

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

is_directory() {
    [ -d "$1" ] && [ ! -L "$1" ]
}

newline='
'
[ "$#" -eq 1 ] || fail '使用方法: ./uninstall.sh --user | --project'
case "$1" in
    --user)
        case ${HOME:-} in
            /*) root=$(CDPATH='' cd -P -- "$HOME" && pwd -P && printf .) || fail 'ホームディレクトリを確認できません。' ;;
            *) fail 'HOME に絶対パスが必要です。' ;;
        esac
        ;;
    --project)
        root=$(git rev-parse --show-toplevel 2>/dev/null && printf .) || fail '対象の Git リポジトリ内で実行してください。'
        ;;
    *) fail '使用方法: ./uninstall.sh --user | --project' ;;
esac
# Remove the output separator and sentinel, retaining newlines in the path.
root=${root%"$newline."}

target=skills/devils-advocate
marker=.devils-advocate-install
lock=.devils-advocate.lock

absent() {
    printf '導入先がありません: %s\n' "${root%/}/.agents/$target"
    exit 0
}

CDPATH=''
cd -P -- "$root" || fail '削除先のルートを開けません。'
if [ ! -e .agents ] && [ ! -L .agents ]; then
    absent
fi
is_directory .agents && cd -P -- .agents || fail '削除先の .agents は実ディレクトリである必要があります。'
actual=$(pwd -P && printf .) || fail '削除先のパスを確認できません。'
[ "${actual%"$newline."}" = "${root%/}/.agents" ] || fail '削除先のパスが変わりました。'

mkdir -m 700 -- "$lock" || fail "別の処理が実行中か、ロックを作成できません: ${root%/}/.agents/$lock"
trap 'rmdir -- "$lock" || :' EXIT
trap 'exit 1' HUP INT TERM

if [ ! -e skills ] && [ ! -L skills ]; then
    absent
fi
is_directory skills || fail '削除先の skills は実ディレクトリである必要があります。'
if [ ! -e "$target" ] && [ ! -L "$target" ]; then
    absent
fi

matches_install() (
    is_directory "$1" && cd -P -- "$1" || exit 1
    is_directory agents || exit 1
    for file in SKILL.md agents/openai.yaml "$marker"; do
        [ -f "$file" ] && [ ! -L "$file" ] || exit 1
    done
    for entry in * .[!.]* ..?*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        case "$entry" in
            SKILL.md|agents|"$marker") ;;
            *) exit 1 ;;
        esac
    done
    for entry in agents/* agents/.[!.]* agents/..?*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        [ "$entry" = agents/openai.yaml ] || exit 1
    done

    [ -f SKILL.md ] && [ ! -L SKILL.md ] || exit 1
    skill_checksum=$(cksum < SKILL.md) || exit 1
    is_directory agents && [ -f agents/openai.yaml ] && [ ! -L agents/openai.yaml ] || exit 1
    metadata_checksum=$(cksum < agents/openai.yaml) || exit 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || exit 1
    printf '%s\n' 'devils-advocate install v1' "$skill_checksum" "$metadata_checksum" | cmp -s - "$marker"
)

is_directory skills && matches_install "$target" || fail "導入記録と一致しないため、内容を保持しました: ${root%/}/.agents/$target"

# Keep interrupted removals outside the directory that Codex scans.
staging=$(mktemp -d ./.devils-advocate-uninstall.XXXXXX) || fail '削除用の一時ディレクトリを作成できません。'
if ! is_directory skills || ! is_directory "$target" || ! is_directory "$staging" ||
    ! mv -- "$target" "$staging/"; then
    rmdir -- "$staging" 2>/dev/null || :
    fail "削除対象を移動できません。退避先を確認してください: ${root%/}/.agents/${staging#./}"
fi
retired=$staging/devils-advocate
recovery=${root%/}/.agents/${retired#./}
(
    is_directory "$staging" && is_directory "$retired" && cd -P -- "$retired" || exit 1
    matches_install . || exit 1
    (
        is_directory agents && cd -P -- agents &&
            [ -f openai.yaml ] && [ ! -L openai.yaml ] && rm -- openai.yaml
    ) || exit 1
    rmdir -- agents || exit 1
    [ -f SKILL.md ] && [ ! -L SKILL.md ] &&
        [ -f "$marker" ] && [ ! -L "$marker" ] && rm -- SKILL.md "$marker"
) || fail "削除を完了できません。退避先を確認してください: $recovery"
is_directory "$staging" && rmdir -- "$retired" "$staging" || fail "退避先を確認してください: $recovery"
printf '削除しました: %s\n' "${root%/}/.agents/$target"
