# Projects

A collection of projects I've built — spanning data engineering, machine learning, and full-stack development.

---

## FAERS Explorer
**Personal Project** | Aug. 2026

An interactive Streamlit dashboard for exploring the FDA Adverse Event Reporting System (FAERS) dataset, designed to make government drug-safety data actually usable and interpretable.

**What I built:**
- An end-to-end Python + pandas ETL pipeline that cleans, deduplicates, and relationally joins 4 quarters (~1.7GB) of raw, unstructured government data into an indexed SQLite database.
- A performance fix for a major scaling bottleneck: added database indexes and rewrote a slow pandas calculation as a SQL `GROUP BY` query, cutting search times to under a second.
- A percentage-based KPI comparing each drug's serious outcome rate against the dataset average — solving the problem where raw report counts make drug trends look misleading (since total reporting volume naturally grows every year).
- 6 interactive Plotly-powered visualizations, deployed publicly on Streamlit with built-in data limitation disclosures for responsible interpretation.

**Tech stack:** Python, Pandas, SQLite, SQL, Streamlit, Plotly

---

## HERcapital
**FidHacks 2026** (Hackathon hosted by Fidelity Investments) | Jul. 2026
🏆 **3rd Place**

A full-stack mobile financial wellness app addressing the financial-literacy gap for young women, built in 48 hours with a 4-person team that I led.

**What I built:**
- Identified the core business problem and led the team from concept to a working pitch in 48 hours.
- Owned the system architecture for the community forum — a space for users to exchange advice and ask about financial opportunities — including the relational database schema and data flow between user profiles, posts, and backend logic.
- Implemented a pre-purchase spending survey, expense categorization, interactive financial literacy tools, and an AI-powered financial assistant scoped specifically to personal finance topics.
- Pitched HERcapital to industry professionals, earning 3rd place at FidHacks 2026.

**Tech stack:** Full-stack mobile development, relational database design, LLM APIs

---

## UTransport
**Texas Convergent** | Jan. 2026 – May 2026

An end-to-end mobile application addressing accessibility gaps in campus transportation for 50,000+ UT Austin students.

**What I built:**
- Researched and identified accessibility gaps in campus transportation, shaping core product requirements: ride requests, live route tracking, and user/employee dashboards.
- Designed and tested rider and driver interface prototypes in Figma, turning research into wireframes that guided the team's build priorities.
- Collaborated cross-functionally to ship the app using a React Native + TypeScript frontend with a Firebase backend, coordinating design and engineering priorities to hit deliverables on schedule.

**Tech stack:** React Native, TypeScript, Firebase, Figma

---

## COVID-19 Patient Severity Classification
**Freshman Research Initiative (FRI) – Big Data in Biology Stream** | Jan. 2026 – Present
*Advisors: Matt Bramble & Dhivya Arasappan*

Research building scalable genomic data pipelines to support differential gene expression analysis and patient severity prediction.

**What I built:**
- Scalable, high-performance data processing pipelines on TACC distributed computing clusters (Python: Pandas, NumPy; Linux) to process genome-wide RNA-seq data from 126 COVID-19 patient samples — including preprocessing, normalization, log transformation, feature selection, and PCA.
- Analytical workflows for genome-wide differential gene expression testing and Reactome pathway enrichment, translating biological questions into testable statistical hypotheses across thousands of features.
- A K-Nearest Neighbors classification model to predict patient severity groups from expression profiles, achieving up to 90% classification accuracy.

**Tech stack:** Python, Pandas, NumPy, scikit-learn, PCA, KNN, Linux, TACC HPC

---

## Animal Testing Sentiment Analysis
**UTEP Coding Like A Data Miner Internship** | Jul. 2023

A social media sentiment analysis project examining public discourse around animal testing.

**What I built:**
- Collected and analyzed 400 tweets across 4 hashtags via the Twitter API in Python (Google Colab), preprocessing and deduplicating data down to 90 unique entries.
- Engineered new categorical features to classify sentiment, animal species, and reasoning behind opinions on animal testing.
- Built data visualizations in Matplotlib and Seaborn to communicate sentiment analysis results and recommend themes for further research attention.

**Tech stack:** Python, Twitter API, Matplotlib, Seaborn, Google Colab
