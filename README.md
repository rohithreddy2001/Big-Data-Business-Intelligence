# Retail Food Waste & Dynamic Markdown Optimization

An end-to-end Big Data & Business Intelligence pipeline that transforms **3.42M+ grocery transactions**, **EU-27 Eurostat food waste benchmarks**, and **German public holiday schedules** through an **AWS S3 cloud data lake** and **MySQL Medallion warehouse** into an interactive **Power BI** decision-support system for evening perishable markdown optimization.

## 1. Business Problem & Objective

Supermarkets experience predictable daily demand peaks between **10:00 and 15:00**, followed by a sharp evening drop-off. Short-shelf-life perishables (**Produce, Dairy & Eggs, Bakery, Deli, Meat & Seafood**) that remain unsold after the evening shopping window spoil overnight, driving preventable food waste and margin erosion.

**Project Goal:**
* Pinpoint the exact **hourly demand cliff** across departments and granular **aisles** (*e.g., Fresh Herbs, Milk, Yogurt, Fresh Bakery*).
* Contextualize store-level spoilage risk against macro-level **European Union (Eurostat)** retail food waste benchmarks.
* Equip store managers with an interactive **What-If Markdown Simulator** to test evening discount recovery thresholds and quantify saved units.

## 2. Data Sources & Geographic Scope

Because SKU-level European supermarket POS logs are proprietary, this architecture combines a high-frequency North American basket dataset as a behavioral demand proxy with official European regulatory and calendar datasets:

| Dataset | Source | Volume / Granularity | Geographic Scope | Role in Pipeline |
| :--- | :--- | :--- | :--- | :--- |
| **Online Grocery Basket Logs** | Instacart (`yasserh/instacart-online-grocery-basket-analysis-dataset`) | `3,421,083` orders; `1,384,617` train order-product line items across 21 departments & 134 aisles | North America (Behavioral Proxy) | Models hourly shopping velocity, reorder rates, and aisle-level perishability |
| **Food Waste by NACE Sector** | Eurostat (`env_wasfw`) | `1,740` annual food waste observations (`870` tonnage rows) across retail, household, and manufacturing sectors | EU-27 (including Germany `DE`) | Provides macro industry benchmarks (`fact_eu_waste_benchmark`) |
| **Public Holiday Calendar** | Nager.Date Public Holidays API | `20` statutory national/regional holidays mapped by day of week | Germany (`DE`) | Flags weekday public holidays affecting store traffic patterns |

## 3. End-to-End Hybrid Cloud & Medallion Architecture

Raw extracts are staged in **AWS S3** before undergoing privacy enforcement, quality auditing, and dimensional aggregation across a 4-layer Medallion architecture in **MySQL**:

```text
[Raw CSVs & APIs] ──► [AWS S3 Raw Landing Zone (s3://<bucket>/raw/)]
                                    │
                                    ▼ (Boto3 Extraction + .env Auth)
                      [1. MySQL: bronze_raw] ──► [2. MySQL: quarantine_errors]
                                    │
                                    ▼ (GDPR SHA-256 Hashing + DQ Checks)
                      [3. MySQL: silver_clean]
                                    │
                                    ▼ (Aisle-Hour Aggregation & Shelf-Life Rules)
                      [4. MySQL: gold_bi (Star Schema)] ──► [Power BI Interactive Dashboard]
```

Medallion Architecture: https://miro.com/app/board/uXjVEDXTOko=/?share_link_id=474891893548

### Stage & Layer Breakdown

1. **Cloud Data Lake (`AWS S3` — Immutable Raw Landing Zone):**
   * Stages raw CSV and JSON extracts under organized prefixes (`raw/instacart/`, `raw/eurostat/`, `raw/holidays/`) to decouple external extraction from relational warehouse ingestion.
   * All AWS IAM keys and MySQL credentials are managed locally via a Git-ignored `.env` file (`python-dotenv`).
2. **`bronze_raw` (Raw Ingestion & Privacy-by-Design):**
   * Reads raw objects directly from AWS S3 via `boto3` and loads them into MySQL with full schema enforcement.
   * **GDPR Art. 5(1)(c) Data Minimization:** Applies salted **SHA-256 pseudonymization** to customer identifiers (`user_id`) upon ingestion so raw PII never propagates downstream.
3. **`quarantine_errors` (Automated Anomaly Isolation):**
   * Captures malformed records, referential integrity mismatches, and out-of-range timestamps for audit traceability without halting pipeline execution (`100%` pass rate verified across all 4 ingested feeds).
4. **`silver_clean` (Standardization & Enrichment):**
   * Flags and imputes `206,209` Missing-At-Random (MAR) `days_since_prior_order` values corresponding to customers' initial orders (`is_first_order_flag`).
   * Filters non-food departments (*e.g., Household, Personal Care, Pets*) to isolate **`1,297,577` food units**.
   * Classifies departments into three operational shelf-life tiers: **High Perishable (1–5 Days)**, **Medium Perishable (7–30 Days)**, and **Shelf-Stable Food (90+ Days)**.
   * Maps 24-hour checkout timestamps into 4 operational retail dayparts: `01_Morning_Rush`, `02_Midday_Peak`, `03_Evening_Shoppers`, and `04_Late_Night_Dropoff`.
5. **`gold_bi` (Analytics-Ready Dimensional Marts):**
   * Aggregates transactions to the **Department + Aisle + Time Slot** grain (`fact_perishable_demand_risk`, `15,432` rows) using SQL window functions to compute `rolling_3hr_units`, `pct_of_daily_peak_demand`, `reorder_rate_pct`, and evening `recommended_markdown_pct`.
   * Maps standardized EU country names (`Germany`, `France`, `Italy`, `Poland`, `Spain`, `Portugal`, `Greece`, `Netherlands`, `Belgium`, `Denmark`, `EU-27 Total`) in `fact_eu_waste_benchmark` (`870` rows).
   * Produces `data_quality_scorecard` verifying 100% row-count reconciliation between Silver and Gold layers (`1,297,577` units).

## 4. Power BI Star Schema Data Model

The semantic model connects into Power BI Desktop via **Import Mode** using a clean `1:*` single-directional Star Schema alongside standalone benchmark and simulation tables:

* **`fact_perishable_demand_risk` (Core Fact Table):** Hourly units sold, markdown-eligible units, reorder velocity, and peak demand ratios at the aisle-hour grain.
* **`dim_product` / `dim_department` (`1:*` Dimension):** Product/department hierarchy, perishability tier, and average shelf life in days.
* **`dim_time_slot` (`1:*` Dimension):** Day name, shopping daypart, weekend indicator, and German weekday holiday flags.
* **`fact_eu_waste_benchmark` (Standalone Macro Reference):** Eurostat annual waste tonnage by standardized country name and NACE supply chain sector.
* **`data_quality_scorecard` (Standalone Governance Log):** Pipeline row counts, quarantine metrics, and GDPR compliance pass rates.
* **`Discount Recovery Rate %` (DAX What-If Parameter):** Dynamic parameter table powering the interactive clearance recovery slider.

## 5. Interactive Power BI Dashboard

Designed as a **single-page bookmarked application** (`#45548A` theme palette) for seamless executive navigation without slicer resets:

1. **Tab 1 — `Demand Review`:**
   * Executive KPI cards (`1.30M` Total Food Units, `749K` High Perishable Units, `198K` Markdown Eligible Units, `61.0%` Weighted Reorder Rate).
   * Perishability volume breakdown donut chart, 24-hour demand curve vs. evening markdown window (`17:00–23:00`), and a Day-vs.-Daypart demand heatmap.
2. **Tab 2 — `EU Aisle Analysis`:**
   * Standardized Eurostat national and sector waste benchmarks (`43.51M` Tonnes EU retail benchmark, clearly labeled as national macro context) paired with store-level `Volatile First-Time Units` (`506.16K`) and an expandable **Department** $\rightarrow$ **Aisle** matrix pinpointing high-risk perishable sub-categories.
3. **Tab 3 — `Markdown Simulator`:**
   * Interactive **Discount Recovery Rate %** What-If slider dynamically updating **Estimated Units Saved** and **Remaining Unrecovered Units** across the 7 perishable departments (`Produce`, `Dairy Eggs`, `Bakery`, `Deli`, `Frozen`, `Meat Seafood`, `Bulk`), paired with a Target Perishable Recovery Gauge and the **Data Quality & EU GDPR Governance Audit Table**.

Power Bi Live Dashboard: https://app.powerbi.com/view?r=eyJrIjoiOTdlMmM5YTYtZDFjOC00ZTY3LWFiMDktMjE2YmQyYzk3ZjA0IiwidCI6ImRmODY3OWNkLWE4MGUtNDVkOC05OWFjLWM4M2VkN2ZmOTVhMCJ9

## 6. Repository Structure

```text
├── BI_Project.ipynb            # End-to-end ETL: Extraction, AWS S3 upload, MySQL Bronze/Silver/Gold & DQ checks
├── data_contract.json          # Formal EU GDPR & Data Governance Act metadata contract
├── data_quality_scorecard.csv  # Reconciled Silver-to-Gold pipeline audit metrics
├── .env.example                # Template for AWS S3 and MySQL environment variables
├── .gitignore                  # Excludes .env credentials, raw_sources/ CSVs, and Python cache
├── powerbi/
│   └── Retail_Food_Waste_Markdown_Optimization.pbix  # Interactive Power BI report (Import Mode)
├── docs/                       # Miro architecture diagrams & presentation assets
└── README.md
```

## 7. How to Reproduce

1. **Environment & Credentials:** Copy `.env.example` to `.env` in the project root and populate `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_DEFAULT_REGION`, `S3_BUCKET_NAME`, and `MYSQL_PASSWORD`.
2. **Database Schemas:** Ensure `bronze_raw`, `quarantine_errors`, `silver_clean`, and `gold_bi` schemas exist on a local MySQL 8.0+ instance.
3. **Run ETL Pipeline:** Execute `BI_Project.ipynb` sequentially to download raw sources, upload them to AWS S3 (`s3://<bucket>/raw/`), ingest into MySQL `bronze_raw` with SHA-256 pseudonymization, validate into `silver_clean`, and build the `gold_bi` Star Schema.
4. **BI Visualization:** Open the `.pbix` file in Power BI Desktop, click **Home $\rightarrow$ Refresh** to pull the latest `gold_bi` tables, and use **`Ctrl + Click`** on the left navigation rail to switch between dashboard bookmarks.
