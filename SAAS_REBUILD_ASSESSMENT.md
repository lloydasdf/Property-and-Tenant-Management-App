# SaaS Rebuild Assessment & Complete Architecture Guide

## Scope reviewed
- Flutter client code under `lib/` (pages, services, widgets, app bootstrap).
- Project configuration files (`pubspec.yaml`, `analysis_options.yaml`, `.gitignore`, `README.md`, `vercel.json`).
- Test and delivery scaffolding currently in repository.

## Executive summary
This codebase is a good **single-tenant/internal operations app foundation**, but not yet SaaS-ready. The main gaps are:
1. **Security and identity model** (anonymous auth + hardcoded backend config).
2. **Missing SaaS tenancy architecture** (no explicit account/workspace isolation model in app layer).
3. **Scalability and maintainability risks** (very large UI files with direct data access).
4. **Operational readiness gaps** (minimal tests, no CI/CD checks, limited documentation).

---

## Critical improvements needed before SaaS launch

### 1) Security and environment hardening (highest priority)
- Replace anonymous sign-in bootstrap with explicit user auth flows (email/password, magic link, SSO, etc.) and role-based access enforcement.
- Move Supabase URL/keys out of source code into environment-driven runtime configuration for each deployment environment.
- Add secure session lifecycle handling (login/logout, token refresh UX, expired-session interception).
- Review storage/public URL strategy to ensure private tenant files are never unintentionally exposed.

### 2) Multi-tenant SaaS data model and authorization
- Introduce explicit SaaS entities in backend + app contract: `account/workspace`, memberships, roles, and permissions.
- Ensure every business record is scoped by workspace/account and protected by database RLS policies.
- Add tenant-aware query helpers and stop issuing unscoped table queries from UI pages.
- Implement tenant switcher/admin context if users can belong to multiple accounts.

### 3) Refactor architecture for scale
- Split oversized page files into feature modules and reusable components.
- Adopt clear layers: UI → application/use-cases → repository contracts → infrastructure data sources.
- Centralize Supabase access behind repositories/services rather than querying inside widget state classes.
- Add typed models/entities for core tables and API responses to reduce dynamic map misuse.

### 4) Product reliability baseline
- Replace default counter test with feature-level unit/widget tests and integration smoke tests.
- Add CI pipeline for format/lint/tests and fail-fast quality gates per PR.
- Add structured error reporting and analytics instrumentation for production.
- Add migration/versioning process for DB schema + rollback strategy.

### 5) SaaS product capabilities to add during rebuild
- Authentication UX + onboarding (invite flows, first workspace setup).
- Subscription/billing integration (plans, trials, payment failures, entitlements).
- Audit logs (who changed what and when).
- Notification system (email/in-app reminders for invoices, overdue items, tasks).
- Data import/export tooling for customer onboarding and retention.

### 6) Delivery and operational improvements
- Replace generic README with setup guide, architecture overview, environments, and deployment process.
- Define environment matrix (`dev`, `staging`, `prod`) with separate Supabase projects and secrets.
- Clarify whether committed web build artifacts are intended; if not, stop tracking generated artifacts.
- Add observability stack: crash reporting, uptime checks, and domain KPIs (MRR, churn, activation).

---

## Complete target architecture map (rebuild blueprint)

This is the recommended folder architecture for rebuilding the entire project as a SaaS product.

```text
lib/
  app/
    app.dart
    bootstrap.dart
    router/
      app_router.dart
      route_guards.dart
    theme/
      app_theme.dart
    di/
      service_locator.dart

  core/
    config/
      env.dart
      flavor.dart
      feature_flags.dart
    constants/
      app_constants.dart
      storage_buckets.dart
      table_names.dart
    errors/
      app_error.dart
      failure.dart
      error_reporter.dart
    logging/
      app_logger.dart
    network/
      connectivity_service.dart
      retry_policy.dart
    utils/
      date_utils.dart
      currency_utils.dart
      validators.dart
    widgets/
      app_scaffold.dart
      loading_state.dart
      empty_state.dart
      error_state.dart

  tenancy/
    domain/
      entities/
        workspace.dart
        membership.dart
        permission.dart
      repositories/
        workspace_repository.dart
      usecases/
        get_current_workspace.dart
        switch_workspace.dart
        get_user_permissions.dart
    data/
      dtos/
        workspace_dto.dart
        membership_dto.dart
      datasources/
        workspace_remote_datasource.dart
      repositories/
        workspace_repository_impl.dart
    presentation/
      providers/
        workspace_provider.dart
      pages/
        workspace_switcher_page.dart
      widgets/
        workspace_badge.dart

  auth/
    domain/
      entities/
        app_user.dart
        auth_session.dart
      repositories/
        auth_repository.dart
      usecases/
        sign_in.dart
        sign_out.dart
        refresh_session.dart
        send_magic_link.dart
    data/
      dtos/
        app_user_dto.dart
      datasources/
        auth_remote_datasource.dart
      repositories/
        auth_repository_impl.dart
    presentation/
      providers/
        auth_provider.dart
      pages/
        sign_in_page.dart
        sign_up_page.dart
        forgot_password_page.dart
      widgets/
        auth_guard.dart

  billing/
    domain/
      entities/
        subscription.dart
        plan.dart
        entitlement.dart
      repositories/
        billing_repository.dart
      usecases/
        get_subscription.dart
        check_entitlement.dart
    data/
      datasources/
        billing_remote_datasource.dart
      repositories/
        billing_repository_impl.dart
    presentation/
      providers/
        billing_provider.dart
      pages/
        billing_page.dart

  features/
    dashboard/
      domain/
      data/
      presentation/
    tenants/
      domain/
      data/
      presentation/
    units/
      domain/
      data/
      presentation/
    leases/
      domain/
      data/
      presentation/
    invoices/
      domain/
      data/
      presentation/
    payments/
      domain/
      data/
      presentation/
    expenses/
      domain/
      data/
      presentation/
    tasks/
      domain/
      data/
      presentation/
    reports/
      domain/
      data/
      presentation/
    files/
      domain/
      data/
      presentation/
    pdf/
      domain/
      data/
      presentation/

  shared/
    models/
      paginated_result.dart
      money.dart
      date_range.dart
    widgets/
      app_button.dart
      app_dialog.dart
      app_table.dart
    extensions/
      context_extensions.dart

  l10n/
    arb/
    generated/

main.dart
```

### Layer responsibilities (strict boundaries)

#### 1) Presentation layer (`presentation/`)
- Contains pages/screens, widgets, and state holders (Provider/Notifier/Bloc).
- No direct Supabase queries.
- Calls use cases only.

#### 2) Domain layer (`domain/`)
- Pure business rules.
- Defines entities, repository contracts, and use cases.
- No Flutter imports, no Supabase imports.

#### 3) Data layer (`data/`)
- Implements repository contracts.
- Maps DTOs ↔ domain entities.
- Handles Supabase-specific requests through datasource classes.

#### 4) Core/shared layer (`core/`, `shared/`)
- Cross-cutting concerns: config, errors, logging, connectivity, common widgets.
- Never import feature presentation classes.

### Dependency rule (must enforce)
- Allowed direction only: `presentation -> domain <- data`.
- `data` depends on `domain` contracts, not vice versa.
- `core` is importable by all layers; it imports none of the features.
- Feature-to-feature imports are forbidden except through `domain` contracts or shared abstractions.

---

## Feature module template (repeat for every domain area)

Use this template for each feature under `lib/features/*`:

```text
features/<feature_name>/
  domain/
    entities/
      <feature_entity>.dart
    repositories/
      <feature_repository>.dart
    usecases/
      get_<feature>.dart
      create_<feature>.dart
      update_<feature>.dart
      delete_<feature>.dart

  data/
    dtos/
      <feature_dto>.dart
    mappers/
      <feature_mapper>.dart
    datasources/
      <feature_remote_datasource>.dart
    repositories/
      <feature_repository_impl>.dart

  presentation/
    providers/
      <feature_provider>.dart
    pages/
      <feature_list_page>.dart
      <feature_detail_page>.dart
      <feature_form_page>.dart
    widgets/
      <feature_table>.dart
      <feature_filters>.dart
      <feature_card>.dart
```

Example (leases):
- `get_active_leases.dart`
- `create_lease.dart`
- `lease_remote_datasource.dart`
- `lease_repository_impl.dart`
- `leases_provider.dart`
- `leases_list_page.dart`

---

## End-to-end request flow (how each screen should work)

1. UI action triggered in page/widget.
2. Presentation provider invokes a use case.
3. Use case calls repository contract.
4. Repository implementation delegates to datasource.
5. Datasource executes Supabase query (workspace-scoped).
6. DTO result mapped to domain entity.
7. Provider updates state and UI re-renders.

This isolates vendor-specific code (Supabase) to the data layer, making migration and scaling easier.

---

## Recommended backend architecture map (Supabase-focused)

```text
supabase/
  migrations/
    0001_init.sql
    0002_workspace_and_membership.sql
    0003_rls_policies.sql
    0004_billing.sql
    0005_audit_log.sql
  seed/
    dev_seed.sql
  functions/
    create-workspace/
    invite-member/
    create-subscription/
    webhooks-stripe/
  policies/
    workspace_policies.sql
    billing_policies.sql
  docs/
    schema-map.md
    rls-matrix.md
```

### Minimum SaaS data entities
- `workspaces`
- `workspace_memberships`
- `workspace_roles`
- `workspace_role_permissions`
- Business tables (tenants/leases/invoices/etc.) with `workspace_id`
- `subscriptions`, `plans`, `entitlements`
- `audit_logs`

### RLS rule baseline
- Every business query includes workspace context.
- User can read/write only records where membership exists for current `workspace_id`.
- Sensitive operations (billing/admin) require role + entitlement checks.

---

## File-level migration map from current project

| Current area | Current pattern | Target location |
|---|---|---|
| `lib/pages/home_page.dart` | UI + query + aggregation mixed | `features/dashboard/{domain,data,presentation}` |
| `lib/pages/lease_details_page.dart` | large monolithic page | `features/leases/presentation/pages` + extracted use cases |
| `lib/pages/reports_page.dart` | data + rendering tightly coupled | `features/reports/domain` + `data` + `presentation` |
| `lib/services/file_service.dart` | direct Supabase + UI-centric file picking | split into `features/files/data` and `presentation` picker adapter |
| `lib/services/*pdf*` | mixed document logic | `features/pdf/domain` + reusable template builder in `data` |
| `lib/main.dart` | bootstrap + env + auth assumptions | `app/bootstrap.dart`, `core/config/env.dart`, `auth/presentation` entrypoint |

---

## Scalable testing architecture map

```text
test/
  unit/
    features/
      leases/
        domain/
        data/
      invoices/
      tasks/
  widget/
    features/
      dashboard/
      leases/
      invoices/
  integration/
    smoke/
      auth_flow_test.dart
      workspace_switch_test.dart
      create_invoice_flow_test.dart
  fixtures/
    fake_dtos/
    fake_entities/
```

### Coverage targets
- Domain/use cases: 80%+
- Repository/data mapping: 70%+
- Critical user journeys: integration smoke coverage for top 10 workflows

---

## Suggested phased rebuild plan

### Phase 0 (1–2 weeks): Foundations
- Finalize tenancy + permission model and DB/RLS design.
- Set environment/secrets strategy and remove hardcoded runtime config.
- Scaffold the new folder architecture (`app`, `core`, `auth`, `tenancy`, `features/*`).

### Phase 1 (2–4 weeks): Secure core
- Implement auth module + workspace context module.
- Build repository/datasource patterns and DI wiring.
- Migrate one vertical slice (`leases` recommended) end-to-end in new architecture.

### Phase 2 (3–6 weeks): Feature migration
- Migrate remaining modules feature-by-feature.
- Add standardized tests per module during migration.
- Add observability, audit logs, and admin controls.

### Phase 3 (2–4 weeks): SaaS go-live readiness
- Add billing/entitlements.
- Finalize onboarding and data migration/import tooling.
- Run load testing, security testing, and release checklists.

---

## Immediate next actions (recommended this week)
1. Create `ARCHITECTURE.md` from this map and treat it as the single source of truth.
2. Create the new `lib/` folder skeleton and enforce import boundaries.
3. Extract `leases` as the pilot feature module.
4. Add RLS matrix document per table and role.
5. Set CI to block merges when lint/tests fail.
