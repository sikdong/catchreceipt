# CatchReceipt

iOS 17 이상에서 스크린샷과 메모를 함께 저장하는 개인용 MVP입니다.

**캡처 → 미리보기 → 공유 → CatchReceipt → 메모 입력 → 저장**

iOS에서 다른 앱 위에 자동 저장 팝업을 띄우는 대신, 스크린샷 미리보기의 공유 메뉴에서 저장 화면을 엽니다. 공유 메뉴에 CatchReceipt가 보이지 않으면 더 보기에서 찾아보세요. 앱의 + 버튼으로 사진 보관함에서 가져올 수도 있습니다. 저장한 이미지를 앱에서 열어 보고 메모를 수정할 수 있습니다.

## Java Spring Boot 서버

JDK 21이 필요합니다. Gradle Wrapper가 첫 실행 때 Gradle을 내려받습니다. `backend/src/main/resources/application.yml`을 만들고 아래 설정을 복사합니다. 이 파일은 Git 추적에서 제외됩니다.

```yaml
spring:
  datasource:
    url: jdbc:h2:file:./data/catchreceipt
  sql:
    init:
      mode: always
  servlet:
    multipart:
      max-file-size: 16MB
      max-request-size: 17MB

catchreceipt:
  token: ${CATCHRECEIPT_TOKEN}
```

PowerShell에서 아래 명령을 실행합니다.

```powershell
cd backend
$env:CATCHRECEIPT_TOKEN = '<무작위로 생성한 24자 이상의 토큰>'
.\gradlew.bat bootRun
```

macOS와 Linux에서는 백엔드 폴더에서 같은 환경 변수를 설정한 뒤 `sh ./gradlew bootRun`을 실행합니다.

서버는 기본 포트 8080에서 실행하고, 이미지와 메모를 실행 폴더의 `data/catchreceipt.mv.db`에 저장합니다. 아이폰에서는 서버에 연결할 수 있는 HTTPS 주소가 필요합니다. Spring Boot에 TLS를 설정하거나 신뢰할 수 있는 인증서를 사용하는 HTTPS 리버스 프록시를 연결하세요. 앱과 확장에 동일한 토큰이 적용되며 토큰 하나로 한 보관함에 접근합니다. 이미지 업로드는 사용자가 저장 버튼을 눌렀을 때 실행합니다.

## iOS 앱

Mac에서 Xcode와 XcodeGen을 준비합니다.

```sh
cd ios
xcodegen generate
open CatchReceipt.xcodeproj
```

1. Xcode에서 CatchReceipt와 CaptureShare 두 타깃에 같은 서명 팀을 선택합니다.
2. 두 타깃에 동일한 App Group을 등록합니다. 기본값은 `group.com.catchreceipt.mobile`입니다. 팀에 맞춰 바꿀 때는 `project.yml`의 두 App Group 값과 `Shared/CaptureAPI.swift`의 값을 함께 변경하고 프로젝트를 다시 생성합니다. 번들 ID 변경 시 확장 ID를 앱 번들 ID로 시작하도록 설정합니다.
3. CatchReceipt 타깃을 아이폰에서 실행합니다. 톱니바퀴 메뉴에 HTTPS 서버 주소와 서버의 토큰을 입력합니다.
4. 다른 앱에서 스크린샷을 찍고 미리보기의 공유 메뉴에서 CatchReceipt를 누릅니다. 메모를 적고 저장한 후 CatchReceipt 앱에서 이미지와 메모를 열어 확인합니다.

## Safari 보관함

1. 위 명령으로 Spring Boot 서버를 실행합니다.
2. Windows 브라우저에서 `http://localhost:8080/library/index.html`을 엽니다. 아이폰 Safari에서는 아이폰이 접속할 수 있는 서버의 HTTPS 주소 뒤에 `/library/index.html`을 붙여 엽니다.
3. 서버를 켤 때 설정한 `CATCHRECEIPT_TOKEN`을 입력합니다.
4. **캡처 추가**를 눌러 사진 보관함에서 스크린샷을 선택하고 저장합니다. 보관함에서 메모를 검색하거나, 캡처를 열어 메모를 수정할 수 있습니다.

웹 보관함은 iOS 앱과 같은 데이터베이스를 사용합니다. Safari에서 사진을 선택해 바로 저장할 수 있습니다.
