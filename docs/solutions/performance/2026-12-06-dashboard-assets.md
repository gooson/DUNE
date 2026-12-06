---
title: 로컬 문서 서버의 응답당 자산 한 번 읽기
tags: [dashboard, docs-server, data-srcdoc, performance]
date: 2026-12-06
category: solution
status: implemented
affected_files:
  - scripts/serve-docs-dashboard.py
  - scripts/tests/test_serve_docs_dashboard.py
---

# 로컬 문서 서버의 응답당 자산 한 번 읽기

## Problem

로컬 대시보드는 중첩 `data-srcdoc`마다 스타일과 스크립트를 삽입한다.
기존 재귀 함수는 같은 경로와 origin을 받으면서도 중첩 단계마다
`design-system.json`을 읽고 파싱하고 `document-ux.js`를 다시 읽었다.
Cardio Atlas 디자인 페이지에서는 파일을 각각 두 번 읽었다.

## Solution

`decorate()`에서 현재 응답에 삽입할 HTML을 한 번 완성한다. 중첩 HTML을
처리하는 `_decorate()`에 같은 문자열을 전달한다. 다음 응답에서는 파일을
다시 읽으므로 서버 실행 중의 자산 편집도 그 응답에 반영된다.

같은 입력으로 디자인 HTML 543개의 생성 응답을 기준 커밋과 비교했다.
모든 결과가 바이트 단위로 일치했고 Cardio Atlas의 읽기는 파일당 두 번에서
한 번으로 줄었다.

## Prevention

중첩 fixture와 연속 응답의 파일 읽기 횟수, CSP·sandbox 및 미디어 참조를
다음 계약 테스트로 확인한다.

```sh
python3 -B -m unittest scripts.tests.test_serve_docs_dashboard
```

## Lessons Learned

경로와 origin이 중첩 처리에서 동일하면 삽입할 HTML 전체를 응답 안에서
공유할 수 있다. 자산 읽기 계측과 바이트 비교로 각각 읽기 비용과 출력
동일성을 검증할 수 있다.
