# BankWatch

가상 모바일 금융 서비스의 로그인 기록에서 이상접속 후보를 탐지하고, 관제 담당자가 원본 근거를 검토해 계정 보호·사건 종료를 처리하는 웹 프로젝트입니다.
관리자는 인증 로그를 등록하고, 필요한 경우 보호를 해제합니다. PostgreSQL에서 후보와 근거, 담당자와 조치 이력을 연결합니다.

[제출 홈페이지](https://us0479.github.io/) · [브라우저 체험](https://us0479.github.io/bankwatch/) · [시연 동영상](https://us0479.github.io/bankwatch/downloads/v1.13/BankWatch_demo.mp4) · [v1.0–v1.13 개발 기록](docs/CHANGELOG.md)

## 제출 자료

| 자료 | 파일 |
| --- | --- |
| 요구사항과 사용자 시나리오 | [시나리오 MD](docs/BankWatch_user-scenario.md) |
| 논리 데이터 모델과 속성 | [ERD PDF](docs/BankWatch_erd.pdf) · [데이터 사전](docs/BankWatch_data_dictionary.md) |
| 요구사항·기능·함수·질의·테스트 | [명세 XLSX](docs/BankWatch_spec.xlsx) · Test 시트에 실제 결과와 판정 기재 |
| 최종 보고서 | [PDF](docs/BankWatch_report.pdf) · [LaTeX 원본](docs/BankWatch_report.tex) · [보고서의 컬럼 표 원본](docs/BankWatch_columns.tex) |
| DB와 응용 프로그램 | [스키마](sql/schema.sql) · [가상 초기 데이터](sql/seed.sql) · [전체 소스](src/) · [Maven 의존성](pom.xml) |
| 발표 | [발표자료 PDF](slides/BankWatch_presentation.pdf) · [PPTX](slides/BankWatch_presentation.pptx) |
| 검증 근거 | [실행 결과](docs/evidence/verification.json) · [QRY-05 실행 계획](docs/evidence/qry05-explain.json) |

## 실행 환경

PostgreSQL 16.16, Java 21, Spring Boot 4.1.2, Spring JDBC, Thymeleaf, Maven Wrapper 3.9.16. Docker Compose는 Java와 DB를 포함한 실행 환경을 준비합니다. 아래 명령은 Linux·macOS의 Bash 또는 Windows의 WSL에서 실행합니다.

## 실행 절차

별도의 새 프로젝트 폴더에서 시작합니다. 다음 명령은 로컬 `.env`에 임의 비밀번호를 생성하고, Docker Compose가 빈 DB에 `schema.sql → seed.sql → grant_runtime.sql` 순서로 적용하도록 합니다. 초기 운영자 계정 생성이 완료되면 웹 서버가 시작됩니다.

```bash
git clone https://github.com/us0479/us0479.github.io.git bankwatch
cd bankwatch
if [ ! -e .env ]; then
  (
    umask 077
    for key in OWNER_DB_PASSWORD APP_DB_PASSWORD BANKWATCH_ADMIN_PASSWORD BANKWATCH_ANALYST_A_PASSWORD BANKWATCH_ANALYST_B_PASSWORD; do
      printf '%s=%s\n' "$key" "$(openssl rand -hex 24)"
    done
    printf 'BANKWATCH_PORT=8080\n'
  ) > .env
fi
docker compose -p bankwatch-demo config --quiet
docker compose -p bankwatch-demo up -d --build
docker compose -p bankwatch-demo ps -a
```

브라우저에서 [http://127.0.0.1:8080/login](http://127.0.0.1:8080/login)을 엽니다. 운영자 ID는 `admin`, `analyst_a`, `analyst_b`이며, 비밀번호는 로컬 `.env`에서 각 운영자에 해당하는 값(`BANKWATCH_ADMIN_PASSWORD`, `BANKWATCH_ANALYST_A_PASSWORD`, `BANKWATCH_ANALYST_B_PASSWORD`)입니다. 웹 포트가 사용 중이면 `.env`의 `BANKWATCH_PORT`와 브라우저 주소의 포트를 함께 변경합니다.

실습 종료 후 `docker compose -p bankwatch-demo down`으로 컨테이너를 정리할 수 있습니다. DB 볼륨은 보존됩니다.

## 네 가지 시연 상황 재현

### 웹에서 정상 흐름과 잘못된 입력 확인

1. `admin`으로 로그인하고 **접속 기록**의 CSV 입력에서 [정상 샘플](samples/events-r02.csv)을 업로드합니다. 새 DB에서 총 7건이 저장됩니다.
2. **경보·사건 → 탐지 실행**에서 한국 시간 `2026-11-02 10:00`부터 `10:10`까지를 선택합니다. 후보 2건 중 대표 성공 이벤트 ID 6을 골라 경보 1건과 근거 6건을 남깁니다. 같은 구간을 다시 탐지하면 신규 경보는 0건입니다.
3. 별도 브라우저 프로필에서 `analyst_a`로 로그인합니다. 경보를 맡아 계정을 보호하고 사건을 종료합니다. 관리자 세션으로 돌아와 보호를 해제하면 사건은 종료 상태를 유지한 채 계정 접근이 가능해지고 배정·잠금·종료·해제 이력이 남습니다.
4. 관리자 세션에서 [미등록 고객 샘플](samples/events-invalid-customer.csv)을 올립니다. 두 번째 데이터 행 오류로 입력 요청이 취소됩니다. 먼저 올린 정상 7건은 유지되고 이번 파일의 신규 행은 0건입니다.

### 격리된 PostgreSQL에서 네 가지 상황 검증

아래 Bash 명령은 단계별로 임시 PostgreSQL 16.16을 만들고 종료 시 제거합니다. Java 21을 설치하고 `java -version`을 확인한 뒤 저장소 루트에서 실행합니다. Maven Wrapper가 필요한 도구와 의존성을 내려받습니다.

| 상황 | 명령 | 확인할 결과 |
| --- | --- | --- |
| 정상 실행 | `bash scripts/test-postgres.sh normal` | 7건 적재, 대표 ID 6, 경보 1건·근거 6건, 재탐지 신규 0건 |
| 동시 트랜잭션 | `bash scripts/test-postgres.sh concurrency` | 경합하는 두 요청 중 한 건 성공, 충돌 409, 사건과 배정 이력 각 1건, 오래된 버전의 변경 거절 |
| 잘못된 입력 | `bash scripts/test-postgres.sh invalid` | 미등록 고객 오류 400, 기존 7건 유지, 앞서 삽입한 신규 행도 롤백 |
| 실행 중 중단·롤백 | `bash scripts/test-postgres.sh rollback` | 보호 처리 중 전용 DB 연결 종료, 보호 원인·버전·이전 이력이 복원되고 새 요청 성공 |

전체 10개 PostgreSQL 통합시험은 `bash scripts/test-postgres.sh all`로 실행합니다. 리포트는 `target/failsafe-reports/`에 생성됩니다.

## 보고서 컴파일

XeLaTeX와 한글 글꼴(Noto Sans CJK KR 또는 UnBatang), DejaVu Sans Mono를 설치한 뒤 실행합니다. 참조하는 PDF와 표 원본은 `docs/`에 있습니다.

```bash
cd docs
xelatex -interaction=nonstopmode -halt-on-error BankWatch_report.tex
xelatex -interaction=nonstopmode -halt-on-error BankWatch_report.tex
```
