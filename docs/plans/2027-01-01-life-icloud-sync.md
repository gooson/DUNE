---
topic: 라이프 기록의 기기 간 동기화
date: 2027-01-01
status: implemented
confidence: medium
related_solutions: [2026-12-23-meal-nutrition-catalog-and-source-integrity]
related_brainstorms: []
---

# 라이프 기록 동기화

## 범위

기존 운동 즐겨찾기·루틴용 KVS와 분리한다. 기존 iCloud 동기화 설정에 따라 기본으로 DUNE에 입력한 수분·카페인, 식사, 습관과 날짜별 로그, 고정을 같은 계정의 CloudKit private DB로 병합한다. 점수, HealthKit 가져오기와 내보내기 작업, 운동·위치·사진, Watch 명령 대기열은 제외한다.

## 영향 파일

- LifeCloudSync.swift, LifeCloudStore.swift, AppOwnedBackup.swift, IntakeStore.swift, MealStore.swift
- DUNEApp.swift, LifeCloudSyncModifier.swift, SettingsDetailView.swift의 기존 강제 동기화 처리
- LifeCloudSyncTests.swift, XcodeGen 프로젝트

## 구현과 확인

1. 기기별 저장소에서 식별자가 있는 행만 추출한다. 실제 로컬 저장 모델과 같은 코드로 읽기와 복원을 시험한다.
2. 직전 동기화와 양쪽의 현재 행을 비교한다. 삭제 표시를 보관하고 동시에 서로 다르게 편집한 행은 덮어쓰지 않는다. 서버 버전이 바뀌면 재조회한다.
3. 기존 iCloud 설정을 그대로 사용한다. 앱이 활성화된 동안 2분마다 변경을 확인하며, 기록 변경 후에는 2초 뒤 동기화를 시도한다. 별도 옵션은 없다. 활성화·변경·재진입·강제 동기화를 연결한다. 계정 변경, 동의 해제, 읽기 실패 때는 전송을 중단한다.
4. 분리된 합성 저장소에서 최초 병합, 재실행, 중복, 수정·삭제, 계정 변경, 실패와 재시도를 확인한다. 기존 설정의 기본 활성화 및 비활성화·재활성화를 검증한다.

## 배포 조건

신규 기능 공지 대상이다. 라이프에 기록하면 자동 반영한다. 기존 설정 → 데이터 및 개인정보 → 강제 동기화로 즉시 요청할 수 있다. App Store 심사 지침 5.1.3(ii)와 개인정보처리방침 검토, 전용 계정 실기기 왕복, 프로덕션 스키마 준비 전에는 배포하지 않는다. 기존 iCloud 안내를 갱신해 라이프 기록의 전송 범위를 알린다. 이전 안내만 본 사용자는 업데이트 후 같은 안내에서 다시 한 번 선택한다. 이 선택 전에는 라이프 기록을 전송하지 않는다. 개인 DB와 암호화는 심사 예외의 근거가 아니다. 기존 Mac 앱은 수신기가 없으므로 양쪽 업데이트가 필요하다.

## 로컬 검증

- 전용 iPhone 18 Pro 27.3에서 LifeCloudSyncTests, HealthSnapshotMirrorContainerFactoryTests, AppOwnedBackupTests, IntakeLedgerTests, MealNutritionTests, LaunchExperiencePlannerTests 100건이 통과했다. 기본 활성화, 기존 설정 끄기와 재활성화, 서로 다른 두 로컬 저장소의 병합·수정·삭제, 부모 삭제와 로그 작성 충돌, 재시작 후 체크포인트 복원과 오프라인 재시도, 계정 변경 차단을 검증했다.
- 네트워크 경계는 합성 전송기를 사용했다. 설치된 iPhone과 Mac의 실제 CloudKit 왕복은 확인하지 않았다. 식사를 저장한 뒤 수분 기록 저장에 실패해도 다시 동기화할 때 식사 변경 내용이 반영된다. 첫 동기화 전에 Watch 기록이 도착하는 경우를 추가한 뒤 영향받는 LifeCloudSyncTests 9건을 다시 실행했다. 삭제 이력보다 먼저 또는 나중에 도착하는 동일 기록이 모두 차단됐다.
- 개인 DB에 DUNELife 타입의 journal Asset을 사용한다. 같은 컨테이너와 동일한 개발 또는 운영 환경이 필요하다. 한 문서의 크기 상한은 32 MiB다. 같은 행을 양쪽에서 다르게 수정하면 충돌한 행은 양쪽에 남고 다른 행은 동기화된다. 충돌을 선택하는 화면은 없다.
- [시작 안내와 설정 화면 8장](../design/phone-design-map/actual/life-icloud-2027-01-01/index.html)을 갱신했다. 전용 iPhone, iPad, Duo 접힘·펼침에서 각각 기존 안내의 두 선택과 설정 경로를 확인했다. 설정에서 기본 활성화, 강제 동기화 탭, 비활성화 후 재실행, 재활성화에 따른 버튼 상태를 확인했다. 첫 시도에서 언어와 Duo의 내비게이션 여백으로 실패한 설정 테스트는 해당 케이스만 수정 후 다시 통과했다. 테스트 중 라이프의 실제 CloudKit 전송은 차단된다.
