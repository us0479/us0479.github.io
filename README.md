# BankWatch

가상 모바일 금융 서비스의 로그인 기록에서 이상접속 후보를 탐지하고, 관제 담당자가 원본 근거를 검토해 계정 보호·사건 종료를 처리하는 웹 프로젝트입니다.
관리자는 인증 로그를 등록하고, 필요한 경우 보호를 해제합니다. PostgreSQL에서 후보와 근거, 담당자와 조치 이력을 연결합니다.

[제출 홈페이지](https://us0479.github.io/) · [브라우저 체험](https://us0479.github.io/bankwatch/) · [시연 동영상](https://youtu.be/XNUG7kCKvv0)

## 제출 자료

| 자료 | 파일 |
| --- | --- |
| 요구사항과 사용자 시나리오 | [시나리오 MD](docs/BankWatch_user-scenario.md) |
| 논리 데이터 모델과 속성 | [ERD PDF](docs/BankWatch_erd.pdf) · [데이터 사전](docs/BankWatch_data_dictionary.md) |
| 요구사항·기능·함수·질의·테스트 | [명세 XLSX](docs/BankWatch_spec.xlsx) · Test 시트에 실제 결과와 판정 기재 |
| 최종 보고서 | [PDF](docs/BankWatch_report.pdf) · [LaTeX 원본](docs/BankWatch_report.tex) · [보고서의 컬럼 표 원본](docs/BankWatch_columns.tex) |
| DB | [스키마](sql/schema.sql) · [가상 초기 데이터](sql/seed.sql) · [앱 DB 역할 권한](sql/grant_runtime.sql) |
| 응용 프로그램 | [전체 소스](src/) · [Maven 의존성](pom.xml) · [CSV 샘플](samples/) |
| 발표 | [발표자료 PDF](slides/BankWatch_presentation.pdf) · [발표 대본](slides/BankWatch_script.txt) |
| 실행 설정 | [환경변수 예시](.env.example) · [Git 제외 규칙](.gitignore) · [설치·실행 절차](#실행-절차) |
| 검증 근거 | [실행 결과](docs/evidence/verification.json) · [QRY-05 실행 계획](docs/evidence/qry05-explain.json) |

## 개발 과정

v1.0–v1.3에서 가상 금융 관제 시나리오와 관계 모델을 정리했고, v1.4–v1.10에서 실제 PostgreSQL과 웹 앱으로 입력 오류·경합·상태 전이를 검증했습니다. v1.11–v1.13에서는 배포 절차를 정리하고, 교수님 피드백을 반영해 금융사의 업무 역할과 DB 설계 근거를 구체화했습니다. [버전별 개발 기록](docs/CHANGELOG.md)

## 실행 환경

PostgreSQL **16.16**, Java **21**, Spring Boot 4.1.2, Spring JDBC, Thymeleaf, Maven Wrapper 3.9.16을 사용합니다. 앱 실행에는 Docker Engine과 Docker Compose v2가 필요합니다. 아래 명령은 Git과 OpenSSL이 설치된 Linux·macOS의 Bash 또는 Windows의 WSL에서 실행합니다.

## 실행 절차

### 1. 저장소 내려받기 및 접속 정보 준비

```bash
git clone https://github.com/us0479/us0479.github.io.git bankwatch
cd bankwatch
```

저장소 루트에서 아래 명령을 실행합니다. Docker Compose가 DB 소유자, 앱 전용 DB 역할, 웹 운영자 세 명의 비밀번호를 로컬 `.env`에서 읽습니다. 설정 형식은 [.env.example](.env.example)에 있습니다.

```bash
if [ ! -e .env ]; then
  (
    set -e
    umask 077
    env_file=$(mktemp .env.bankwatch.XXXXXX)
    trap 'rm -f -- "$env_file"' EXIT
    {
      for key in OWNER_DB_PASSWORD APP_DB_PASSWORD BANKWATCH_ADMIN_PASSWORD BANKWATCH_ANALYST_A_PASSWORD BANKWATCH_ANALYST_B_PASSWORD; do
        password=$(openssl rand -hex 24)
        printf '%s=%s\n' "$key" "$password"
      done
      printf 'BANKWATCH_PORT=8080\n'
    } > "$env_file"
    mv -- "$env_file" .env
  )
fi
docker compose -p bankwatch-demo config --quiet
```

### 2. 스키마 생성 및 가상 초기 데이터 등록

```bash
docker compose -p bankwatch-demo up -d --wait db
docker compose -p bankwatch-demo exec -T db psql -X -v ON_ERROR_STOP=1 \
  -U postgres -d bankwatch \
  -c 'SELECT rule_code, window_seconds, threshold_count FROM bankwatch.detection_rule;'
```

새 DB 볼륨에서는 [schema.sql](sql/schema.sql)로 테이블·제약조건·인덱스를 만들고, [seed.sql](sql/seed.sql)로 가상 고객과 탐지 규칙을 넣은 뒤 [grant_runtime.sql](sql/grant_runtime.sql)로 앱 역할의 권한을 설정합니다. 확인 쿼리에는 `R02 | 600 | 5`가 표시됩니다. 기존 볼륨으로 다시 실행하면 저장된 데이터를 이어서 사용합니다.

### 3. 운영자 생성 및 웹 앱 실행

```bash
docker compose -p bankwatch-demo up -d --build app
docker compose -p bankwatch-demo ps -a
```

상태 목록에서 `db`는 `healthy`, `bootstrap`은 `Exited (0)`, `app`은 `Up`을 확인합니다. `bootstrap`은 운영자 생성 완료 후 정상 종료하는 일회성 서비스입니다. 브라우저에서 [http://127.0.0.1:8080/](http://127.0.0.1:8080/)를 열어 BankWatch 관제 센터에 로그인합니다.

| 웹 운영자 ID | `.env`에서 확인할 비밀번호 항목 | 시연에서 하는 일 |
| --- | --- | --- |
| `admin` | `BANKWATCH_ADMIN_PASSWORD` | CSV 등록, R02 탐지, 계정 보호 해제 |
| `analyst_a` | `BANKWATCH_ANALYST_A_PASSWORD` | 경보 담당 배정, 고객 계정 보호, 사건 종료 |
| `analyst_b` | `BANKWATCH_ANALYST_B_PASSWORD` | 같은 미배정 경보에 담당 배정 요청 |

웹 포트가 사용 중이면 `.env`의 `BANKWATCH_PORT`와 브라우저 주소의 포트를 함께 바꿉니다. 시작 오류는 `docker compose -p bankwatch-demo logs --tail=50 db bootstrap app`으로 확인합니다. 실습 종료 후 `docker compose -p bankwatch-demo down`으로 컨테이너를 정리하면 DB 볼륨은 보존됩니다.

## 네 가지 시연 상황 재현

### SC-01 · 정상 실행과 결과 검증

1. 브라우저 A에서 `admin`으로 로그인합니다. **접속 기록 → 로그 입력**에서 **정상 샘플 7건** 또는 [저장소의 정상 샘플](samples/events-r02.csv)을 내려받습니다. 파일을 선택해 **검사 후 저장**을 누릅니다. 새 DB에서 가상 고객 `C1001`의 기록이 7건 저장되고, 10분 구간 집계는 로그인 실패 5건과 신규 기기 성공 2건입니다.
2. **경보·사건 → 탐지 실행**에서 시작 `2026-11-02 10:00`, 종료 `2026-11-02 10:10`을 선택하고 **탐지 시작**을 누릅니다. 탐지 구간은 한국 표준시(KST, UTC+9)로 입력하고 로그의 발생 시각을 기준으로 판정합니다. 시작 시각은 포함하고 종료 시각은 제외합니다. R02는 같은 고객의 고정 10분 구간에서 신규 기기 성공 전 실패가 5건 이상인지를 확인합니다. 이 샘플의 후보 성공 2건 중 첫 성공 ID 6을 대표로 골라 **신규 경보 1건·근거 6건**을 저장합니다. 같은 구간을 재탐지하면 **신규 경보 0건**입니다.
3. 별도 브라우저 프로필 B에서 `analyst_a`로 로그인합니다. 첫 프로필의 `admin` 세션도 열어 둡니다. **경보·사건**에서 `C1001`의 경보를 선택하고 **이 사건 맡기**를 누릅니다. **조사 중** 상태와 담당자 A를 확인합니다. 사유를 적어 **보호 잠금**을 저장한 뒤 **사건 종료**에서 사유와 판정을 선택해 저장합니다. 화면에서 사건은 **종료**, 계정은 **보호 잠금**으로 표시됩니다.
4. 브라우저 A로 돌아와 **새로고침**을 누르고 같은 경보를 엽니다. 잠금 원인 사건을 확인하고 사유를 적어 **잠금 해제**를 저장합니다. 사건은 **종료**, 계정은 **접근 가능**으로 표시됩니다. 처리 이력에는 **담당자 배정 → 계정 잠금 → 사건 종료 → 잠금 해제**가 남습니다.

### SC-02 · 동시 트랜잭션

새 테스트 DB에서 SC-01의 2단계까지 진행해 **미배정** 경보를 만듭니다. 서로 다른 두 브라우저 프로필에서 각각 `analyst_a`, `analyst_b`로 로그인해 같은 경보를 열고 **이 사건 맡기**를 누릅니다. 한 사람에게만 배정되고 다른 쪽에는 이미 배정됐다는 메시지(HTTP 409)가 표시됩니다. 실제 DB 요청을 겹치게 하려면 아래 표의 `concurrency` 시험을 실행합니다. 사건과 배정 이력이 각각 1건인지, 이전 버전의 변경 요청이 기존 변경을 덮어쓰지 않는지 확인합니다.

### SC-03 · 잘못된 입력

SC-01에서 정상 7건이 저장된 뒤, 관리자 세션의 **접속 기록 → 로그 입력**에서 **고객 참조 오류 2건** 또는 [저장소의 오류 샘플](samples/events-invalid-customer.csv)을 선택해 **검사 후 저장**을 누릅니다. 헤더를 제외한 두 번째 데이터 행의 미등록 고객 오류(HTTP 400)를 확인합니다. 첫 번째 행은 유효하지만 같은 업로드 요청에 속하므로 함께 롤백됩니다. 접속 기록을 다시 조회하면 **기존 7건 유지·이번 파일 신규 0건**입니다.

### SC-04 · 실행 중 중단과 롤백

아래 표의 `rollback` 시험을 실행합니다. 이 시험은 임시 DB에서 고객의 잠금 원인과 사건 버전이 갱신된 뒤, 이력 삽입을 기다리는 업무 연결을 커밋 전에 종료합니다. 기존 배정 이력 1건, 잠금 원인 없음, 사건 버전 0이 유지되는지 확인합니다. 이후 새 연결로 같은 보호 요청을 실행해 잠금 원인과 보호 이력이 함께 저장되고 사건 버전이 1이 되는지 확인합니다.

### 격리된 PostgreSQL에서 네 가지 상황 검증

Docker가 실행 중인지 확인한 뒤 **호스트에 설치한 Java 21**로 다음 명령을 저장소 루트에서 실행합니다. 각 명령은 임시 PostgreSQL 16.16에서 필요한 데이터를 직접 준비하고 종료 시 시험용 컨테이너를 제거합니다. Maven Wrapper가 필요한 도구와 의존성을 내려받습니다.

| 상황 | 명령 | 확인할 결과 |
| --- | --- | --- |
| 정상 실행 | `bash scripts/test-postgres.sh normal` | 7건 적재, 대표 ID 6, 경보 1건·근거 6건, 재탐지 신규 0건 |
| 동시 트랜잭션 | `bash scripts/test-postgres.sh concurrency` | 경합하는 두 요청 중 한 건 성공, 충돌 409, 사건과 배정 이력 각 1건, 이전 버전의 변경 거절 |
| 잘못된 입력 | `bash scripts/test-postgres.sh invalid` | 미등록 고객 오류 400, 기존 7건 유지, 앞서 삽입한 신규 행도 롤백 |
| 실행 중 중단과 롤백 | `bash scripts/test-postgres.sh rollback` | 커밋 전 DB 연결 종료, 기존 상태 유지, 새 보호 요청 성공 |

전체 10개 PostgreSQL 통합시험은 `bash scripts/test-postgres.sh all`로 실행합니다. 리포트는 `target/failsafe-reports/`에 생성됩니다.

## 시연 동영상

최종 시연 영상은 약 3분 36초이며 화면 자막으로 진행합니다. 브라우저 A는 관리자, 브라우저 B는 관제 담당자 세션입니다. **3:12부터** 격리된 PostgreSQL에서 실행한 연결 중단과 롤백 시험의 결과를 보여 줍니다. [YouTube에서 시연 보기](https://youtu.be/XNUG7kCKvv0)

| 시작 시각 | 장면 | 화면에서 확인할 내용 |
| --- | --- | --- |
| 0:00 | 관리자 로그인과 로그 입력 | 정상 CSV를 내려받아 등록합니다. 접속 기록 7건과 10분 집계의 실패 5건·성공 2건을 확인합니다. |
| 0:38 | R02 탐지와 재탐지 | KST 10:00~10:10을 탐지합니다. 후보 성공 2건에서 경보 1건과 근거 6건이 저장되고, 재탐지의 신규 경보는 0건입니다. |
| 1:13 | 담당자 별도 로그인과 사건 배정 | 두 번째 브라우저에서 담당자 A가 같은 미배정 경보를 열고 맡습니다. 경보 상세가 조사 중으로 바뀌고 담당자가 표시됩니다. |
| 1:41 | 계정 보호와 사건 종료 | 담당자가 사유를 입력해 보호 잠금을 적용한 뒤 사건을 종료합니다. 사건이 종료된 뒤에도 계정은 잠금 상태입니다. |
| 2:03 | 관리자 잠금 해제와 이력 확인 | 첫 브라우저로 돌아와 원인 사건을 확인하고 잠금을 풉니다. 배정·잠금·종료·해제 이력과 각 조치자를 확인합니다. |
| 2:33 | 잘못된 CSV 입력과 롤백 | 미등록 고객이 있는 두 번째 데이터 행에서 오류가 납니다. 기존 7건이 유지되고 실패한 파일의 신규 행은 0건입니다. |
| 2:55 | 동시 선점 시험의 결과 | 이미 배정됐다는 충돌 화면과 함께, 한 요청만 성공하고 사건과 배정 이력이 각각 1건이라고 자막에 표시됩니다. |
| 3:03 | 이전 사건 버전 요청의 결과 | 이전 버전으로 종료를 요청하면 409를 반환하고 먼저 반영된 보호 상태가 유지됩니다. |
| 3:12 | SC-04 · 중단 전 상태 확인 | 별도 DB 연결에서 보호 원인 없음, 사건 버전 0, 배정 이력 1건을 확인합니다. |
| 3:18 | SC-04 · 커밋 전 연결 종료와 롤백 | 보호 원인과 버전이 갱신된 뒤 이력 저장 직전에 업무 DB 연결을 끊습니다. 별도 연결에서 세 값이 중단 전과 동일한지 확인합니다. |
| 3:27 | SC-04 · 새 보호 요청 성공 | 새 요청이 성공해 보호 원인 사건, 버전 1, 보호 이력 1건이 함께 저장됩니다. |

영상의 **CSV 입력 오류(SC-03)**는 파일 단위 롤백을, **실행 중 중단(SC-04)**은 업무 연결 종료에 따른 조치 단위 롤백을 보여 줍니다. SC-04 영상은 격리 시험의 실행 결과를 화면에 정리한 것이며, 위의 `rollback` 명령으로 재현할 수 있습니다. [최종 보고서의 테스트 결과](docs/BankWatch_report.pdf)

## 보고서 컴파일

XeLaTeX와 한글 글꼴(Noto Serif CJK KR 또는 UnBatang), DejaVu Sans Mono를 설치한 뒤 실행합니다. 참조하는 PDF와 표 원본은 `docs/`에 있습니다.

```bash
cd docs
xelatex -interaction=nonstopmode -halt-on-error BankWatch_report.tex
xelatex -interaction=nonstopmode -halt-on-error BankWatch_report.tex
```
