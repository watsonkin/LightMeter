# Tip IAP load failure — diagnosis & ASC checklist

**Symptom:** Tip sheet shows **“Couldn’t load tip options.”** + **Retry** (EN) / **无法加载打赏选项** (ZH).

**Code path:** `TipSheet` → `TipStore.loadProducts()` → `Product.products(for:)` for the three tip IDs. An empty catalog (or a thrown StoreKit error) sets `loadState = .failed`. That empty catalog is StoreKit’s normal response when products are not available from the active store environment — it is **not** evidence of a wrong Product ID string in app code.

---

## 1. Root cause (this investigation)

| Layer | Verdict |
|-------|---------|
| Product IDs in code | **OK** — match `Configuration.storekit` + `Tips_Product_Spec.md` |
| Local StoreKit config | **OK for Xcode Debug** — `LightMeter` scheme → `Configuration.storekit` |
| Tip UI / StoreKit 2 call | **OK** — fails closed when catalog is empty (by design) |
| App Store Connect | **Most likely cause** when seeing the error on device / TestFlight / Archive, or any run **without** the StoreKit Configuration file |

**Product IDs (must match ASC exactly):**

| Tier | Product ID | US price |
|------|------------|----------|
| 1 | `com.watstudio.LightMeter.tip.tier1` | $0.99 |
| 2 | `com.watstudio.LightMeter.tip.tier2` | $2.99 |
| 3 | `com.watstudio.LightMeter.tip.tier3` | $5.99 |

Bundle ID: `com.watstudio.LightMeter` · Team ID in project: `47X29NB898`

---

## 2. Quick triage (2 minutes)

1. **How are you running the app?**
   - **Xcode → Run (Debug)** with scheme StoreKit Configuration = `Configuration.storekit` → tips should load offline from the local file. If they don’t: Product → Scheme → Edit Scheme → Run → Options → **StoreKit Configuration** = `Configuration.storekit`, then clean + re-run.
   - **TestFlight / App Store / Archive / Release without local StoreKit file** → StoreKit talks to Apple. Empty tip list almost always means **ASC agreements / missing or incomplete IAP products / sandbox**, not a Swift bug.
2. Open Console / Xcode logs and filter `TipStore`. After the small hardening change, a failed load logs missing Product IDs and hints.
3. Retry once after network is up; cold start can briefly return `[]` (app now auto-retries once after ~0.6s).

---

## 3. ASC checklist for Watson (exact steps)

Do these in order. Stop when tip options appear in a Sandbox / TestFlight build.

### A. Agreements (blocks *all* IAP)

1. [ ] Open [App Store Connect](https://appstoreconnect.apple.com) → **Agreements, Tax, and Banking** (协议、税务和银行业务).
2. [ ] **Paid Applications** agreement status = **Active** (已生效). If “Pending User Info” / expired → complete it.
3. [ ] **Banking** account status = **Active**.
4. [ ] **Tax** forms status = **Active** for every required region.
5. [ ] Wait until statuses flip to Active (can take hours after submit). Tip products will not load while Paid Apps is incomplete.

### B. App record

1. [ ] **My Apps** → app with Bundle ID **`com.watstudio.LightMeter`** (create if missing; see `ASC_Launch_Checklist.md` §C).
2. [ ] App is free; IAP tips are separate consumables.
3. [ ] Note the numeric **Apple ID** of the app (App Information) for review notes / StoreKit sync later.

### C. Create the three consumable tips

For **each** of the three Product IDs above:

1. [ ] App → **Monetization** → **In-App Purchases** → **+** → **Consumable**.
2. [ ] **Product ID** = exact string from the table (immutable — no typos).
3. [ ] **Reference Name** (internal): `Tip Tier 1 – 0.99` / `Tip Tier 2 – 2.99` / `Tip Tier 3 – 5.99`.
4. [ ] **Price** = US $0.99 / $2.99 / $5.99 (other storefronts auto-convert).
5. [ ] Localization **English (U.S.)** + **Simplified Chinese**:
   - Display Name: `Tip $0.99` / `Tip $2.99` / `Tip $5.99` and `打赏 $0.99` / `打赏 $2.99` / `打赏 $5.99`
   - Description EN: `Optional tip to support LightMeter development. Does not unlock features.`
   - Description ZH: `自愿打赏，支持测光表的持续开发。不会解锁任何功能。`
6. [ ] **审核信息 → 审核截图（必填才能「添加以供审核」）** — see §3.C.1 below.
7. [ ] Save. Status should become **Ready to Submit** (准备提交) — not Missing Metadata.

Full field copy: [`Tips_Product_Spec.md`](Tips_Product_Spec.md) §3.

### C.1 Type check + review screenshot (ASC blocker)

**Type (类型) — must be Consumable / 消耗型**

| Expected | Why |
|----------|-----|
| **Consumable（消耗型）** | Tips are voluntary, no unlock, user may tip again |
| Not Non-Consumable（非消耗型） | That is for one-time unlocks; wrong for tip jars |

- Open each IAP → confirm type is **消耗型 / Consumable**. Type is set at creation and **cannot be changed**.
- If you created **非消耗型** by mistake: do **not** keep using it. Create **new** Consumable products. Product IDs are permanent — if `…tip.tier1/2/3` are already burned on Non-Consumables, pick new IDs and update `TipStore` + `Configuration.storekit` (ask for a PR).
- Blue note about “first IAP / first non-consumable must ship with an app version”: normal ASC copy. Even for **Consumables**, the **first** IAP still has to be attached on the **App version** page and submitted **with** that version (not alone). It does **not** mean tips should be Non-Consumable.

**Screenshot to upload (审核截图)**

Upload the **tip sheet UI** showing all three tiers + Confirm — same image is fine for tier1 / tier2 / tier3.

| Use | Path / how |
|-----|------------|
| **EN (prefer for ASC)** | Project store: `media/asc-iap-review-tip-sheet-en.jpg` (EV Measure tip sheet, three tiers + Confirm) |
| ZH design reference | `DesignOptions/tips-ui-02-tip-sheet.jpg` in the repo |
| Better still | Device screenshot of the live Tip sheet, tiers + prices visible |

Do **not** upload: App Icon alone, home metering UI only, or the thanks screen without the tier list.

Where in ASC: IAP → **审核信息 (Review Information)** → **截图 (Screenshot)** → upload → Save → then **添加以供审核** unlocks (still attach IAPs on the app version before Submit).

### D. Attach IAPs to the version & sandbox test

1. [ ] App version page → **In-App Purchases and Subscriptions** → add all three tip products.
2. [ ] Users and Access → **Sandbox** → create a Sandbox Apple ID (not your real Apple ID).
3. [ ] On device: Settings → Developer → **Sandbox Apple Account** (or App Store sign-out + first purchase prompts sandbox) → sign in with Sandbox tester.
4. [ ] Install a build that hits Apple’s servers:
   - TestFlight, **or**
   - Xcode Run with scheme **StoreKit Configuration = None** (so it uses sandbox, not the local file).
5. [ ] Open tip sheet → three prices appear → purchase once per tier.
6. [ ] If still empty after A–C are green: wait 1–2 hours for ASC propagation, delete app, reinstall, Retry.

### E. Submit with the app (production)

1. [ ] New build uploaded; version includes the three IAPs.
2. [ ] Review Notes include Product IDs (draft in `ASC_China_drafts.md`).
3. [ ] After App Review approval, tips sell in selected storefronts.

---

## 4. What is *not* the bug

- Wrong Product ID constants in `TipStore` / `Configuration.storekit` (they already match the spec).
- Missing Retry UI (already present).
- Needing “Restore Purchases” (consumable tips intentionally have none).

---

## 5. Local Xcode-only verification

1. Open `LightMeter.xcodeproj`.
2. Scheme **LightMeter** → Run → Options → StoreKit Configuration = **`Configuration.storekit`**.
3. Run on simulator or device → tip sheet should show $0.99 / $2.99 / $5.99 without ASC.
4. To validate ASC/sandbox instead, set StoreKit Configuration to **None** and use a Sandbox Apple ID after §3 is done.

---

## 6. Related files

- `LightMeter/TipStore.swift` — load / purchase
- `LightMeter/TipSheet.swift` — error UI
- `LightMeter/Configuration.storekit` — local catalog
- `StoreListing/Tips_Product_Spec.md` — product definition
- `StoreListing/ASC_Launch_Checklist.md` — full launch list
