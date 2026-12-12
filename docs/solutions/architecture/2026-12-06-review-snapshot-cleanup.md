---
title: "리뷰 스냅샷 생성 실패 정리"
tags: [codex-context, review-snapshot, temporary-files, enospc]
date: 2026-12-06
category: architecture
status: implemented
---

# 리뷰 스냅샷 생성 실패 정리

## Problem

`codex-context.py snapshot`에서 manifest 쓰기가 실패하면 exit 1과 오류를 반환하지만 임시 폴더에 Git 패치가 남았다. 임시 Git 저장소의 manifest 쓰기에 ENOSPC를 주입해 `branch.patch`, `staged.patch`, `unstaged.patch`가 남는 것을 확인했다.

## Solution

실행마다 `tempfile.mkdtemp`로 전용 디렉터리를 만들고 패치, manifest, 결과 크기 계산을 하나의 생성 단계로 처리한다. 생성 중 예외가 발생하면 이 디렉터리만 삭제한다. 삭제도 실패하면 경로와 오류를 stderr에 표시하고 최초 예외를 다시 발생시킨다. 성공 시 기존 형식으로 경로와 요약을 출력한다.

## Prevention

`python3 -B -m unittest scripts.tests.test_codex_context`는 Git diff와 manifest 쓰기 실패를 주입한다. 실패한 실행의 파일 제거, 이전 스냅샷 보존, 정상 스냅샷의 `check` 성공을 검증한다. 강제 프로세스 종료처럼 정리 코드가 실행될 수 없는 상황에서는 임시 폴더가 남을 수 있다.
