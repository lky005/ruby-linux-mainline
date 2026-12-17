#!/bin/bash
# P0: shallow clone linux v7.3.7 from USTC mirror and configure branches.
set -euo pipefail

DEST=/path/to/ruby-linux-src

if [ -e "$DEST" ]; then
    echo "ERROR: $DEST already exists" >&2
    exit 1
fi

echo "== clone (depth 1, tag v7.3.7, USTC) =="
git clone --single-branch --branch v7.3.7 --depth 1 \
    https://mirrors.ustc.edu.cn/linux.git "$DEST"

cd "$DEST"

git remote rename origin mirror-ustc
git remote add stable https://mirrors.tuna.tsinghua.edu.cn/git/linux-stable.git
git remote add upstream https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git

git config user.name lky005
git config user.email lky005@users.noreply.github.com
git config core.autocrlf false
git config advice.detachedHead false

# Base branch pinned at the tag; never receives merges.
git switch -c ruby/7.3-base
git switch -c dev/ruby-7.3

echo "== state =="
git log --oneline -1
git branch -vv
git remote -v
head -5 Makefile | grep -E "^(VERSION|PATCHLEVEL|SUBLEVEL)"
du -sh .git
