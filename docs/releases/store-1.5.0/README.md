# DUNE 1.5.0 (1) 출시 자료

[직전 새 소식 이후 변경](https://github.com/gooson/DUNE/compare/a27ec4391...89f75cf61)에서 여덟 가지 기능을 골랐다. [앱 카탈로그](../../../DUNE/Data/Resources/whats-new/1.5.0.json)는 영어·한국어·일본어 제목, 요약, 시작 경로, 사진 설명을 [공유 문자열](../../../Shared/Resources/Localizable.xcstrings)에서 읽는다. 1.4.0의 72개 항목은 최근·대표 표시를 제외하고 보존한다.

[스토어 초안](whats-new.json)은 한국어, 미국 영어, 일본어, 스페인어, 중국어 간체와 번체를 지원한다. 최근 음식 검색과 빵 개수 조절은 기존 식사 기록의 입력 개선으로 스토어 설명에 덧붙였다. 시작 화면 전환과 지표의 강조 방식은 별도 조작이 없어 독립 카드에서 제외했다.

## 공지와 실제 사용 경로

| 항목 | 시작 경로와 확인할 결과 | 조건과 원본 |
|---|---|---|
| 활동 링과 배지 | Activity → 활동 링 → 날짜를 선택해 달성률을 확인한다. 배지에서 획득일 기록으로 돌아간다. | [활동 요약 읽기와 세 가지 목표·실적](../../design/phone-design-map/actual/activity-rings-2026-12-26/index.html) |
| 회복과 수면 | Today → 회복 & 수면에서 지표나 막대를 눌러 날짜별 수면을 비교한다. | [평소 범위는 이전 7일 이상 측정 시 표시](../../design/phone-design-map/actual/today-recovery-sleep-2026-12-26/index.html). [오늘 기록이 없으면 최근 수면 날짜 표시](../../design/phone-design-map/actual/latest-recorded-sleep-2026-12-26/index.html) |
| 다음 세트 | 근력 운동의 휴식 화면에서 추천과 계획을 비교해 유지하거나 적용한다. | [지원 iPhone의 Apple Intelligence와 Watch 연결이 필요하며 사진은 합성 응답](../../design/phone-design-map/actual/next-set-coach-2026-12-26/index.html) |
| 실내외 전환 | 걷기·달리기 중 실내 또는 실외를 눌러 구간을 바꾼다. 일시 정지 중에는 재개할 때 바뀐다. | [위치 접근이 없으면 경로 미기록](../../design/phone-design-map/actual/cardio-environment-2026-12-27/index.html) |
| 기간 기록 공유 | Today → 걸음 수 → 기록에서 기간을 선택하고 공유를 누른다. 전체 기록과 그래프 중심 배치를 비교한다. | [주간 합성 기록](../../design/phone-design-map/actual/period-history-share-2026-12-24/index.html) |
| 운동 이미지 편집 | Activity → 운동 기록 → 공유에서 표시 항목을 펼쳐 장소와 경로를 따로 설정한다. | [기록에 따라 표시할 수 있는 항목이 달라짐](../../design/phone-design-map/actual/workout-share-live-2026-12-24/index.html) |
| 인바디 검토 | Wellness → 기록 추가 → 인바디 결과 가져오기에서 원본과 수치를 대조하고 수정하거나 제외한다. | [예시 결과지와 수정 전후](../../design/phone-design-map/actual/inbody-review-2026-12-25/index.html) |
| 자개 테마 | 설정 → 외관 → 현재 테마에서 자개를 적용하고 Activity의 날갯짓을 살펴본다. | [두 시점의 실제 화면](../../design/phone-design-map/actual/nacre-motion-2026-12-29/index.html). 동작 줄이기·저전력 모드에서는 정지 화면 |

[원본과 HEIC의 경로·해시·기기·언어](media-provenance.json)는 공개 가능한 합성 예제 20장을 원본 해상도로 변환한 기록이다. 기능 소개용 사진과 [1.5.0 새 소식 자체의 실제 화면](../../design/phone-design-map/actual/whats-new-1.5.0/index.html)을 구분한다.

## 제출 준비

일반 머지 후 해당 커밋에서 Release 아카이브와 App Store 배포용 IPA를 만든다. 앱과 위젯 네 번들의 버전·서명, 두 앱의 Game Center 권한, 카탈로그와 사진 원본 일치를 확인한다. 스토어에서는 새 버전 준비 상태에서 6개 언어의 문구를 저장하고 다시 읽는다. 빌드 업로드와 심사 제출은 별도 단계다.
