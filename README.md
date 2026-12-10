# Akoma Fitness Studio — Data Foundation

Data model, normalized PostgreSQL 3NF schema, business-question SQL queries, and parameterized Java JDBC data-access layer for **Akoma Fitness Studio**.

---

## Repository Structure

| File | Purpose |
|---|---|
| [MODEL.md](MODEL.md) | Conceptual & Logical ERDs (Crow's Foot), 3NF verification, Ambiguity Log, `CLASS_WAITLIST` improvement, and Design Rationale. |
| [erd-logical.jpg](erd-logical.jpg) | Visual Crow's Foot Logical ERD diagram. |
| [sql/01_schema.sql](sql/01_schema.sql) | PostgreSQL 3NF DDL (`btree_gist` exclusion constraints, capacity lock & audit triggers, `ON DELETE RESTRICT`, waitlist views). |
| [sql/02_seed.sql](sql/02_seed.sql) | Clean migration of `data/*.csv` plus zero-activity test records and an upcoming `VIRTUAL` session. |
| [sql/03_queries.sql](sql/03_queries.sql) | Annotated SQL answers to all 5 questions in [BUSINESS_QUESTIONS.md](BUSINESS_QUESTIONS.md) plus the waitlist demand report. |
| [pom.xml](pom.xml) & `src/main/java/com/akoma/fitness/` | Maven JDBC Data-Access Layer (`MemberDao`, `ClassSessionDao`, `DatabaseConfig`, `AkomaDalDemo`). |
| [data/](data/) | Original source CSV exports (`class_bookings.csv`, `plans.csv`, `plan_changes.csv`). |

---

## Quick Start (PostgreSQL + Maven JDBC)

### 1. Start PostgreSQL in Docker & Create Database
```powershell
docker run --name labdb -e POSTGRES_PASSWORD=lab -p 5432:5432 -d postgres:17
docker exec -i labdb psql -U postgres -c "CREATE DATABASE akoma_fitness;"
```

### 2. Load Schema, Seed Data & Run Queries
```powershell
Get-Content sql/01_schema.sql -Raw | docker exec -i labdb psql -U postgres -d akoma_fitness -v ON_ERROR_STOP=1
Get-Content sql/02_seed.sql   -Raw | docker exec -i labdb psql -U postgres -d akoma_fitness -v ON_ERROR_STOP=1
Get-Content sql/03_queries.sql -Raw | docker exec -i labdb psql -U postgres -d akoma_fitness -v ON_ERROR_STOP=1
```

### 3. Run Automated Tests & the Java JDBC CRUD Demo
```powershell
mvn test
```
Run the standalone demo:
```powershell
$env:AKOMA_DB_PASSWORD = "lab"
mvn compile exec:java
```
Connection settings default to `jdbc:postgresql://localhost:5432/akoma_fitness` (`postgres`) and can be overridden via environment variables (`AKOMA_DB_URL`, `AKOMA_DB_USER`, `AKOMA_DB_PASSWORD`) or `-Dakoma.db.*` system properties.
