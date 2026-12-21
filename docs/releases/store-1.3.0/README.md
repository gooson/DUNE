# DUNE 1.3.0 App Store ASO

미국 영어 상품 페이지의 검색어와 앱 소개를 갱신했다. [메타데이터](metadata.json)는 App Store Connect에 저장한 값이다.

| 항목 | 값 |
|---|---|
| 제목 | DUNE: Readiness & Gym Log |
| 부제 | Workout, Sleep & Recovery |
| 검색어 | 100자 |
| 프로모션 문구 | 121자 |
| 설명 | 1,311자 |

[App Store Connect의 iOS 초안](https://appstoreconnect.apple.com/apps/6759668686/distribution/ios/version/inflight)을 `PREPARE_FOR_SUBMISSION`으로 생성했다. `en-US`의 다섯 필드를 API로 저장하고 재조회하여 정확히 일치하는 것을 확인했다. 다른 다섯 로케일의 메타데이터와 배포 중인 1.2.0의 앱 정보·버전 메타데이터도 대조했다. 모두 기존 값과 일치했다.

운동 이후 Apple 시스템 평점 요청을 별도 기능으로 구현했다. 시스템 평가 요청은 별도 새로운 기능 마케팅 공지 대상에서 제외한다. iPhone, iPad, Duo 접힘·펼침에서 실제 표시·닫기와 동일 버전 재요청 제한을 검증하고 캡처를 [디자인맵](../../design/phone-design-map/actual/workout-rating-2026-12-21/index.html)에 등록했다. 1.3.0의 바이너리 연결 및 심사 제출은 이후 진행한다.

운동 외 Today의 컨디션 상세, Life의 습관 빠른 기록, Wellness의 지난밤 수면 상세에서도 조건 충족 후 시스템 평점 요청을 지원한다. 설정의 앱 정보에서 직접 평가 메뉴를 사용할 수 있다. 평점 요청 확대는 새 기능 홍보 대상에서 제외한다. [실제 네 기기 상태의 검증 캡처](../../design/phone-design-map/actual/rating-expansion-2026-12-21/index.html).
