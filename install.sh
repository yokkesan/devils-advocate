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
[ "$#" -eq 1 ] || fail '使用方法: ./install.sh --user | --project'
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
    *) fail '使用方法: ./install.sh --user | --project' ;;
esac
# Remove the output separator and sentinel, retaining newlines in the path.
root=${root%"$newline."}

case "$0" in
    */*) source_dir=${0%/*} ;;
    *) source_dir=. ;;
esac
source_dir=$(CDPATH='' cd -P -- "${source_dir:-/}" && pwd -P && printf .) || fail '配布元を確認できません。'
source_dir=${source_dir%"$newline."}

CDPATH=''
cd -P -- "$root" || fail '導入先のルートを開けません。'
actual=$(pwd -P && printf .) || fail '導入先のパスを確認できません。'
[ "${actual%"$newline."}" = "$root" ] || fail '導入先のパスが変わりました。'
if [ ! -e .agents ] && [ ! -L .agents ]; then
    mkdir .agents 2>/dev/null || is_directory .agents || fail '導入先の .agents を作成できません。'
fi
is_directory .agents && cd -P -- .agents || fail '導入先の .agents は実ディレクトリである必要があります。'
actual=$(pwd -P && printf .) || fail '導入先のパスを確認できません。'
[ "${actual%"$newline."}" = "${root%/}/.agents" ] || fail '導入先のパスが変わりました。'

lock=.devils-advocate.lock
stage=$lock/devils-advocate
target=skills/devils-advocate
marker=.devils-advocate-install
stage_created=false

mkdir -m 700 -- "$lock" || fail "別の処理が実行中か、ロックを作成できません: ${root%/}/.agents/$lock"
cleanup() {
    if [ "$stage_created" = true ] && is_directory "$lock" && is_directory "$stage"; then
        if is_directory "$stage/agents"; then
            rm -f -- "$stage/agents/openai.yaml"
            rmdir -- "$stage/agents" || :
        fi
        rm -f -- "$stage/SKILL.md" "$stage/$marker"
        rmdir -- "$stage" || :
    fi
    rmdir -- "$lock" || :
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

if [ ! -e skills ] && [ ! -L skills ]; then
    mkdir skills || fail '導入先の skills を作成できません。'
fi
is_directory skills || fail '導入先の skills は実ディレクトリである必要があります。'
[ ! -e "$target" ] && [ ! -L "$target" ] || fail "既存の同名項目を保持しました: ${root%/}/.agents/$target"

is_directory "$lock" || fail 'ロックのパスが変わりました。'
mkdir -- "$stage"
stage_created=true
is_directory "$lock" && is_directory "$stage" || fail '準備先のパスが変わりました。'
mkdir -- "$stage/agents"
(
    is_directory "$lock" && is_directory "$stage" && cd -P -- "$stage" || exit 1
    set -C
    is_directory "$source_dir/agents" &&
        [ -f "$source_dir/agents/openai.yaml" ] && [ ! -L "$source_dir/agents/openai.yaml" ] &&
        is_directory agents &&
        cat -- "$source_dir/agents/openai.yaml" > agents/openai.yaml || exit 1
    [ -f "$source_dir/SKILL.md" ] && [ ! -L "$source_dir/SKILL.md" ] &&
        cat -- "$source_dir/SKILL.md" > SKILL.md || exit 1
    [ -f SKILL.md ] && [ ! -L SKILL.md ] || exit 1
    skill_checksum=$(cksum < SKILL.md) || exit 1
    is_directory agents && [ -f agents/openai.yaml ] && [ ! -L agents/openai.yaml ] || exit 1
    metadata_checksum=$(cksum < agents/openai.yaml) || exit 1
    printf '%s\n' 'devils-advocate install v1' "$skill_checksum" "$metadata_checksum" > "$marker"
) || fail 'スキルの配置準備に失敗しました。'

# Move the prepared directory into skills, with its policy already in place.
is_directory "$lock" && is_directory "$stage" && is_directory skills || fail '導入先のパスが変わりました。'
[ ! -e "$target" ] && [ ! -L "$target" ] || fail "既存の同名項目を保持しました: ${root%/}/.agents/$target"
mv -n -- "$stage" skills/ || fail 'スキルを配置できません。'
[ ! -e "$stage" ] && [ ! -L "$stage" ] || fail '導入先に同名項目が現れたため、配置を中止しました。'
printf '導入しました: %s\n' "${root%/}/.agents/$target"
