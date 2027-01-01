-- CreateSchema
CREATE SCHEMA IF NOT EXISTS "public";

-- CreateEnum
CREATE TYPE "OrgType" AS ENUM ('PENGELOLA', 'PEMERINTAH', 'BANK_SAMPAH', 'SEKOLAH', 'PERUMAHAN', 'PERUSAHAAN');

-- CreateEnum
CREATE TYPE "RoleCode" AS ENUM ('SUPER_ADMIN', 'ADMIN', 'GOVERNMENT', 'BANK_OPERATOR', 'WORKER', 'CITIZEN');

-- CreateEnum
CREATE TYPE "CategoryCode" AS ENUM ('ORGANIK', 'ANORGANIK', 'RESIDU', 'B3');

-- CreateEnum
CREATE TYPE "ServiceType" AS ENUM ('RUMAH_TANGGA', 'ORGANIK', 'ANORGANIK', 'DAUR_ULANG', 'JUMLAH_BESAR', 'SAMPAH_LIAR', 'KHUSUS');

-- CreateEnum
CREATE TYPE "PickupStatus" AS ENUM ('MENUNGGU', 'DISETUJUI', 'DITUGASKAN', 'MENUJU_LOKASI', 'TIBA', 'PROSES', 'SELESAI', 'GAGAL', 'JADWAL_ULANG', 'DIBATALKAN', 'DITOLAK');

-- CreateEnum
CREATE TYPE "ReportStatus" AS ENUM ('BARU', 'TERVERIFIKASI', 'DITUGASKAN', 'DITANGANI', 'SELESAI', 'DITOLAK');

-- CreateEnum
CREATE TYPE "ReportKind" AS ENUM ('MENUMPUK', 'LIAR', 'PEMBUANGAN_ILEGAL', 'TEMPAT_PENUH', 'SUNGAI', 'FASILITAS_UMUM', 'LAINNYA');

-- CreateEnum
CREATE TYPE "ImageKind" AS ENUM ('PERMINTAAN', 'SEBELUM', 'SESUDAH', 'KENDALA');

-- CreateEnum
CREATE TYPE "FacilityType" AS ENUM ('TPA', 'TPS', 'TPS3R', 'PUSAT_DAUR_ULANG', 'KOMPOS', 'PENERIMA_B3');

-- CreateEnum
CREATE TYPE "DepositStatus" AS ENUM ('DIAJUKAN', 'DITERIMA', 'DITOLAK', 'DIBATALKAN');

-- CreateEnum
CREATE TYPE "RecommendationStatus" AS ENUM ('DIUSULKAN', 'DITERIMA', 'DITOLAK');

-- CreateTable
CREATE TABLE "users" (
    "id" UUID NOT NULL,
    "email" TEXT NOT NULL,
    "phone" TEXT,
    "password_hash" TEXT NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "must_change_pass" BOOLEAN NOT NULL DEFAULT false,
    "email_verified_at" TIMESTAMPTZ,
    "failed_logins" INTEGER NOT NULL DEFAULT 0,
    "locked_until" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_profiles" (
    "user_id" UUID NOT NULL,
    "full_name" TEXT NOT NULL,
    "photo_id" UUID,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "user_profiles_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "roles" (
    "code" "RoleCode" NOT NULL,
    "name" TEXT NOT NULL,

    CONSTRAINT "roles_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "permissions" (
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,

    CONSTRAINT "permissions_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "role_permissions" (
    "role_code" "RoleCode" NOT NULL,
    "permission_code" TEXT NOT NULL,

    CONSTRAINT "role_permissions_pkey" PRIMARY KEY ("role_code","permission_code")
);

-- CreateTable
CREATE TABLE "user_roles" (
    "user_id" UUID NOT NULL,
    "role_code" "RoleCode" NOT NULL,

    CONSTRAINT "user_roles_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "user_sessions" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "token_hash" TEXT NOT NULL,
    "prev_hash" TEXT,
    "device" TEXT,
    "last_used_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ NOT NULL,
    "revoked_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "verification_codes" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "purpose" TEXT NOT NULL,
    "code_hash" TEXT NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "expires_at" TIMESTAMPTZ NOT NULL,
    "used_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "verification_codes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "invitations" (
    "id" UUID NOT NULL,
    "email" TEXT NOT NULL,
    "role_code" "RoleCode" NOT NULL,
    "org_id" UUID NOT NULL,
    "waste_bank_id" UUID,
    "code_hash" TEXT NOT NULL,
    "expires_at" TIMESTAMPTZ NOT NULL,
    "accepted_at" TIMESTAMPTZ,
    "created_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "invitations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_addresses" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "label" TEXT NOT NULL DEFAULT 'Rumah',
    "street" TEXT NOT NULL,
    "village_id" TEXT NOT NULL,
    "lat" DOUBLE PRECISION,
    "lng" DOUBLE PRECISION,
    "is_primary" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "user_addresses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "organizations" (
    "id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "type" "OrgType" NOT NULL,
    "parent_id" UUID,
    "phone" TEXT,
    "address" TEXT,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "policy" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "organizations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "organization_members" (
    "user_id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "joined_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "organization_members_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "regions" (
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "province" TEXT NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "regions_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "districts" (
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "region_code" TEXT NOT NULL,

    CONSTRAINT "districts_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "villages" (
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "district_code" TEXT NOT NULL,

    CONSTRAINT "villages_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "service_areas" (
    "district_code" TEXT NOT NULL,
    "org_id" UUID NOT NULL,

    CONSTRAINT "service_areas_pkey" PRIMARY KEY ("district_code")
);

-- CreateTable
CREATE TABLE "waste_facilities" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "type" "FacilityType" NOT NULL,
    "address" TEXT,
    "lat" DOUBLE PRECISION NOT NULL,
    "lng" DOUBLE PRECISION NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "waste_facilities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_categories" (
    "code" "CategoryCode" NOT NULL,
    "name" TEXT NOT NULL,
    "color" TEXT NOT NULL,
    "guidance" TEXT NOT NULL,
    "separate" BOOLEAN NOT NULL DEFAULT false,
    "density" DOUBLE PRECISION NOT NULL,

    CONSTRAINT "waste_categories_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "waste_items" (
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "category_code" "CategoryCode" NOT NULL,
    "recyclable" TEXT NOT NULL,
    "sorting" TEXT NOT NULL,
    "handling" TEXT NOT NULL,
    "education" TEXT NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "waste_items_pkey" PRIMARY KEY ("code")
);

-- CreateTable
CREATE TABLE "waste_classifications" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "image_id" UUID,
    "item_code" TEXT,
    "category_code" "CategoryCode",
    "confidence" DOUBLE PRECISION NOT NULL,
    "status" TEXT NOT NULL,
    "objects" JSONB NOT NULL DEFAULT '[]',
    "mixed" BOOLEAN NOT NULL DEFAULT false,
    "hazardous" BOOLEAN NOT NULL DEFAULT false,
    "model_version" TEXT NOT NULL,
    "corrected_item" TEXT,
    "corrected_category" "CategoryCode",
    "corrected_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "waste_classifications_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "pickup_requests" (
    "id" UUID NOT NULL,
    "code" TEXT NOT NULL,
    "org_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "service_type" "ServiceType" NOT NULL,
    "category_code" "CategoryCode" NOT NULL,
    "classification_id" UUID,
    "report_id" UUID,
    "volume_liters" DOUBLE PRECISION NOT NULL,
    "estimated_kg" DOUBLE PRECISION NOT NULL,
    "actual_kg" DOUBLE PRECISION,
    "actual_liters" DOUBLE PRECISION,
    "lat" DOUBLE PRECISION NOT NULL,
    "lng" DOUBLE PRECISION NOT NULL,
    "address" TEXT NOT NULL,
    "village_id" TEXT NOT NULL,
    "note" TEXT,
    "preferred_date" DATE NOT NULL,
    "preferred_time" TEXT NOT NULL,
    "schedule_id" UUID,
    "scheduled_date" DATE,
    "scheduled_time" TEXT,
    "priority" INTEGER NOT NULL DEFAULT 0,
    "status" "PickupStatus" NOT NULL DEFAULT 'MENUNGGU',
    "status_note" TEXT,
    "completed_at" TIMESTAMPTZ,
    "client_key" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pickup_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "pickup_request_images" (
    "id" UUID NOT NULL,
    "pickup_id" UUID NOT NULL,
    "file_id" UUID NOT NULL,
    "kind" "ImageKind" NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "pickup_request_images_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "pickup_schedules" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "date" DATE NOT NULL,
    "time" TEXT NOT NULL,
    "employee_id" UUID,
    "vehicle_id" UUID,
    "route" JSONB,
    "note" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "pickup_schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "pickup_assignments" (
    "pickup_id" UUID NOT NULL,
    "employee_id" UUID NOT NULL,
    "vehicle_id" UUID,
    "sequence" INTEGER NOT NULL DEFAULT 0,
    "assigned_by" UUID,
    "assigned_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "started_at" TIMESTAMPTZ,
    "arrived_at" TIMESTAMPTZ,
    "finished_at" TIMESTAMPTZ,

    CONSTRAINT "pickup_assignments_pkey" PRIMARY KEY ("pickup_id")
);

-- CreateTable
CREATE TABLE "pickup_status_logs" (
    "id" UUID NOT NULL,
    "pickup_id" UUID NOT NULL,
    "from" "PickupStatus",
    "to" "PickupStatus" NOT NULL,
    "note" TEXT,
    "by_user_id" UUID,
    "event_key" TEXT,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "pickup_status_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "pickup_ratings" (
    "pickup_id" UUID NOT NULL,
    "employee_id" UUID NOT NULL,
    "stars" INTEGER NOT NULL,
    "comment" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "pickup_ratings_pkey" PRIMARY KEY ("pickup_id")
);

-- CreateTable
CREATE TABLE "waste_reports" (
    "id" UUID NOT NULL,
    "code" TEXT NOT NULL,
    "org_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "kind" "ReportKind" NOT NULL,
    "description" TEXT NOT NULL,
    "lat" DOUBLE PRECISION NOT NULL,
    "lng" DOUBLE PRECISION NOT NULL,
    "address" TEXT,
    "village_id" TEXT NOT NULL,
    "occurred_at" TIMESTAMPTZ NOT NULL,
    "priority" INTEGER NOT NULL DEFAULT 0,
    "status" "ReportStatus" NOT NULL DEFAULT 'BARU',
    "admin_note" TEXT,
    "closed_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "waste_reports_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_report_images" (
    "id" UUID NOT NULL,
    "report_id" UUID NOT NULL,
    "file_id" UUID NOT NULL,
    "kind" "ImageKind" NOT NULL DEFAULT 'PERMINTAAN',

    CONSTRAINT "waste_report_images_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "employees" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "employee_no" TEXT NOT NULL,
    "position" TEXT NOT NULL,
    "daily_capacity" INTEGER NOT NULL DEFAULT 20,
    "categories" "CategoryCode"[],
    "districts" TEXT[],
    "active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "employees_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "employee_schedules" (
    "id" UUID NOT NULL,
    "employee_id" UUID NOT NULL,
    "weekday" INTEGER NOT NULL,
    "start" TEXT NOT NULL,
    "end" TEXT NOT NULL,

    CONSTRAINT "employee_schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "employee_locations" (
    "employee_id" UUID NOT NULL,
    "pickup_id" UUID NOT NULL,
    "lat" DOUBLE PRECISION NOT NULL,
    "lng" DOUBLE PRECISION NOT NULL,
    "accuracy" DOUBLE PRECISION,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "employee_locations_pkey" PRIMARY KEY ("employee_id")
);

-- CreateTable
CREATE TABLE "vehicles" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "plate" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "capacity_liters" DOUBLE PRECISION NOT NULL,
    "capacity_kg" DOUBLE PRECISION NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "vehicles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "vehicle_assignments" (
    "vehicle_id" UUID NOT NULL,
    "employee_id" UUID NOT NULL,
    "since" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "vehicle_assignments_pkey" PRIMARY KEY ("vehicle_id")
);

-- CreateTable
CREATE TABLE "employee_task_logs" (
    "id" UUID NOT NULL,
    "employee_id" UUID NOT NULL,
    "pickup_id" UUID,
    "kind" TEXT NOT NULL,
    "note" TEXT NOT NULL,
    "event_key" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "employee_task_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_classification_logs" (
    "id" UUID NOT NULL,
    "user_id" UUID,
    "model_version" TEXT,
    "latency_ms" INTEGER NOT NULL,
    "status" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_classification_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_prediction_logs" (
    "id" UUID NOT NULL,
    "org_id" UUID,
    "kind" TEXT NOT NULL,
    "method" TEXT NOT NULL,
    "input" JSONB NOT NULL,
    "output" JSONB NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_prediction_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_recommendations" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "kind" TEXT NOT NULL,
    "payload" JSONB NOT NULL,
    "status" "RecommendationStatus" NOT NULL DEFAULT 'DIUSULKAN',
    "decided_by" UUID,
    "decided_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_recommendations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_model_versions" (
    "version" TEXT NOT NULL,
    "purpose" TEXT NOT NULL,
    "metrics" JSONB NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_model_versions_pkey" PRIMARY KEY ("version")
);

-- CreateTable
CREATE TABLE "assistant_logs" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "engine" TEXT NOT NULL,
    "tools" TEXT[],
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "assistant_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_banks" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "address" TEXT NOT NULL,
    "phone" TEXT,
    "lat" DOUBLE PRECISION NOT NULL,
    "lng" DOUBLE PRECISION NOT NULL,
    "hours" JSONB NOT NULL DEFAULT '[]',
    "active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMPTZ,

    CONSTRAINT "waste_banks_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_bank_operators" (
    "user_id" UUID NOT NULL,
    "bank_id" UUID NOT NULL,

    CONSTRAINT "waste_bank_operators_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "waste_prices" (
    "id" UUID NOT NULL,
    "bank_id" UUID NOT NULL,
    "item_code" TEXT NOT NULL,
    "category_code" "CategoryCode" NOT NULL,
    "price_per_kg" INTEGER NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "waste_prices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_bank_customers" (
    "id" UUID NOT NULL,
    "bank_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "number" TEXT NOT NULL,
    "balance" INTEGER NOT NULL DEFAULT 0,
    "joined_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "waste_bank_customers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_deposits" (
    "id" UUID NOT NULL,
    "code" TEXT NOT NULL,
    "bank_id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "item_code" TEXT NOT NULL,
    "category_code" "CategoryCode" NOT NULL,
    "planned_date" DATE NOT NULL,
    "estimated_kg" DOUBLE PRECISION,
    "actual_kg" DOUBLE PRECISION,
    "price_per_kg" INTEGER,
    "amount" INTEGER,
    "status" "DepositStatus" NOT NULL DEFAULT 'DIAJUKAN',
    "note" TEXT,
    "handled_by" UUID,
    "handled_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "waste_deposits_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "waste_transactions" (
    "id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "deposit_id" UUID,
    "kind" TEXT NOT NULL,
    "amount" INTEGER NOT NULL,
    "balance" INTEGER NOT NULL,
    "note" TEXT,
    "by_user_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "waste_transactions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notifications" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "title" TEXT NOT NULL,
    "body" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "ref_id" TEXT,
    "dedupe_key" TEXT,
    "read_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notifications_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notification_preferences" (
    "user_id" UUID NOT NULL,
    "push" BOOLEAN NOT NULL DEFAULT true,
    "email" BOOLEAN NOT NULL DEFAULT false,

    CONSTRAINT "notification_preferences_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "device_tokens" (
    "token" TEXT NOT NULL,
    "user_id" UUID NOT NULL,
    "session_id" UUID,
    "platform" TEXT NOT NULL,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "device_tokens_pkey" PRIMARY KEY ("token")
);

-- CreateTable
CREATE TABLE "audit_logs" (
    "id" UUID NOT NULL,
    "org_id" UUID,
    "user_id" UUID,
    "actor" TEXT,
    "action" TEXT NOT NULL,
    "entity" TEXT NOT NULL,
    "entity_id" TEXT,
    "detail" JSONB,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "audit_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "security_events" (
    "id" UUID NOT NULL,
    "user_id" UUID,
    "kind" TEXT NOT NULL,
    "detail" TEXT,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "security_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "consent_records" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "kind" TEXT NOT NULL,
    "version" TEXT NOT NULL,
    "granted" BOOLEAN NOT NULL,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "consent_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "access_logs" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "resource" TEXT NOT NULL,
    "ref_id" TEXT NOT NULL,
    "at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "access_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "stored_files" (
    "id" UUID NOT NULL,
    "owner_id" UUID NOT NULL,
    "org_id" UUID,
    "purpose" TEXT NOT NULL,
    "mime" TEXT NOT NULL,
    "size" INTEGER NOT NULL,
    "sha256" TEXT NOT NULL,
    "object_key" TEXT,
    "data" BYTEA,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "stored_files_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "app_settings" (
    "key" TEXT NOT NULL,
    "value" JSONB NOT NULL,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "app_settings_pkey" PRIMARY KEY ("key")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- CreateIndex
CREATE UNIQUE INDEX "users_phone_key" ON "users"("phone");

-- CreateIndex
CREATE INDEX "users_created_at_idx" ON "users"("created_at");

-- CreateIndex
CREATE INDEX "user_roles_role_code_idx" ON "user_roles"("role_code");

-- CreateIndex
CREATE INDEX "user_sessions_user_id_idx" ON "user_sessions"("user_id");

-- CreateIndex
CREATE INDEX "verification_codes_user_id_purpose_idx" ON "verification_codes"("user_id", "purpose");

-- CreateIndex
CREATE INDEX "invitations_email_idx" ON "invitations"("email");

-- CreateIndex
CREATE INDEX "user_addresses_user_id_idx" ON "user_addresses"("user_id");

-- CreateIndex
CREATE INDEX "organizations_parent_id_idx" ON "organizations"("parent_id");

-- CreateIndex
CREATE UNIQUE INDEX "organizations_name_type_key" ON "organizations"("name", "type");

-- CreateIndex
CREATE INDEX "organization_members_org_id_idx" ON "organization_members"("org_id");

-- CreateIndex
CREATE INDEX "districts_region_code_idx" ON "districts"("region_code");

-- CreateIndex
CREATE INDEX "villages_district_code_idx" ON "villages"("district_code");

-- CreateIndex
CREATE INDEX "service_areas_org_id_idx" ON "service_areas"("org_id");

-- CreateIndex
CREATE INDEX "waste_facilities_org_id_idx" ON "waste_facilities"("org_id");

-- CreateIndex
CREATE INDEX "waste_items_category_code_idx" ON "waste_items"("category_code");

-- CreateIndex
CREATE INDEX "waste_classifications_user_id_created_at_idx" ON "waste_classifications"("user_id", "created_at");

-- CreateIndex
CREATE INDEX "waste_classifications_created_at_idx" ON "waste_classifications"("created_at");

-- CreateIndex
CREATE UNIQUE INDEX "pickup_requests_code_key" ON "pickup_requests"("code");

-- CreateIndex
CREATE UNIQUE INDEX "pickup_requests_report_id_key" ON "pickup_requests"("report_id");

-- CreateIndex
CREATE INDEX "pickup_requests_org_id_status_idx" ON "pickup_requests"("org_id", "status");

-- CreateIndex
CREATE INDEX "pickup_requests_org_id_created_at_idx" ON "pickup_requests"("org_id", "created_at");

-- CreateIndex
CREATE INDEX "pickup_requests_org_id_scheduled_date_idx" ON "pickup_requests"("org_id", "scheduled_date");

-- CreateIndex
CREATE INDEX "pickup_requests_user_id_created_at_idx" ON "pickup_requests"("user_id", "created_at");

-- CreateIndex
CREATE INDEX "pickup_requests_village_id_idx" ON "pickup_requests"("village_id");

-- CreateIndex
CREATE UNIQUE INDEX "pickup_requests_user_id_client_key_key" ON "pickup_requests"("user_id", "client_key");

-- CreateIndex
CREATE INDEX "pickup_request_images_pickup_id_idx" ON "pickup_request_images"("pickup_id");

-- CreateIndex
CREATE INDEX "pickup_schedules_org_id_date_idx" ON "pickup_schedules"("org_id", "date");

-- CreateIndex
CREATE INDEX "pickup_schedules_employee_id_date_idx" ON "pickup_schedules"("employee_id", "date");

-- CreateIndex
CREATE INDEX "pickup_assignments_employee_id_idx" ON "pickup_assignments"("employee_id");

-- CreateIndex
CREATE UNIQUE INDEX "pickup_status_logs_event_key_key" ON "pickup_status_logs"("event_key");

-- CreateIndex
CREATE INDEX "pickup_status_logs_pickup_id_at_idx" ON "pickup_status_logs"("pickup_id", "at");

-- CreateIndex
CREATE INDEX "pickup_ratings_employee_id_idx" ON "pickup_ratings"("employee_id");

-- CreateIndex
CREATE UNIQUE INDEX "waste_reports_code_key" ON "waste_reports"("code");

-- CreateIndex
CREATE INDEX "waste_reports_org_id_status_idx" ON "waste_reports"("org_id", "status");

-- CreateIndex
CREATE INDEX "waste_reports_user_id_idx" ON "waste_reports"("user_id");

-- CreateIndex
CREATE INDEX "waste_report_images_report_id_idx" ON "waste_report_images"("report_id");

-- CreateIndex
CREATE UNIQUE INDEX "employees_user_id_key" ON "employees"("user_id");

-- CreateIndex
CREATE UNIQUE INDEX "employees_employee_no_key" ON "employees"("employee_no");

-- CreateIndex
CREATE INDEX "employees_org_id_idx" ON "employees"("org_id");

-- CreateIndex
CREATE UNIQUE INDEX "employee_schedules_employee_id_weekday_key" ON "employee_schedules"("employee_id", "weekday");

-- CreateIndex
CREATE INDEX "employee_locations_at_idx" ON "employee_locations"("at");

-- CreateIndex
CREATE UNIQUE INDEX "vehicles_plate_key" ON "vehicles"("plate");

-- CreateIndex
CREATE INDEX "vehicles_org_id_idx" ON "vehicles"("org_id");

-- CreateIndex
CREATE UNIQUE INDEX "vehicle_assignments_employee_id_key" ON "vehicle_assignments"("employee_id");

-- CreateIndex
CREATE UNIQUE INDEX "employee_task_logs_event_key_key" ON "employee_task_logs"("event_key");

-- CreateIndex
CREATE INDEX "employee_task_logs_employee_id_created_at_idx" ON "employee_task_logs"("employee_id", "created_at");

-- CreateIndex
CREATE INDEX "ai_classification_logs_created_at_idx" ON "ai_classification_logs"("created_at");

-- CreateIndex
CREATE INDEX "ai_prediction_logs_org_id_created_at_idx" ON "ai_prediction_logs"("org_id", "created_at");

-- CreateIndex
CREATE INDEX "ai_recommendations_org_id_status_idx" ON "ai_recommendations"("org_id", "status");

-- CreateIndex
CREATE INDEX "assistant_logs_user_id_created_at_idx" ON "assistant_logs"("user_id", "created_at");

-- CreateIndex
CREATE INDEX "waste_banks_org_id_idx" ON "waste_banks"("org_id");

-- CreateIndex
CREATE INDEX "waste_bank_operators_bank_id_idx" ON "waste_bank_operators"("bank_id");

-- CreateIndex
CREATE UNIQUE INDEX "waste_prices_bank_id_item_code_key" ON "waste_prices"("bank_id", "item_code");

-- CreateIndex
CREATE UNIQUE INDEX "waste_bank_customers_number_key" ON "waste_bank_customers"("number");

-- CreateIndex
CREATE UNIQUE INDEX "waste_bank_customers_bank_id_user_id_key" ON "waste_bank_customers"("bank_id", "user_id");

-- CreateIndex
CREATE UNIQUE INDEX "waste_deposits_code_key" ON "waste_deposits"("code");

-- CreateIndex
CREATE INDEX "waste_deposits_bank_id_status_idx" ON "waste_deposits"("bank_id", "status");

-- CreateIndex
CREATE INDEX "waste_deposits_customer_id_idx" ON "waste_deposits"("customer_id");

-- CreateIndex
CREATE UNIQUE INDEX "waste_transactions_deposit_id_key" ON "waste_transactions"("deposit_id");

-- CreateIndex
CREATE INDEX "waste_transactions_customer_id_created_at_idx" ON "waste_transactions"("customer_id", "created_at");

-- CreateIndex
CREATE UNIQUE INDEX "notifications_dedupe_key_key" ON "notifications"("dedupe_key");

-- CreateIndex
CREATE INDEX "notifications_user_id_created_at_idx" ON "notifications"("user_id", "created_at");

-- CreateIndex
CREATE INDEX "device_tokens_user_id_idx" ON "device_tokens"("user_id");

-- CreateIndex
CREATE INDEX "audit_logs_org_id_at_idx" ON "audit_logs"("org_id", "at");

-- CreateIndex
CREATE INDEX "audit_logs_at_idx" ON "audit_logs"("at");

-- CreateIndex
CREATE INDEX "security_events_at_idx" ON "security_events"("at");

-- CreateIndex
CREATE INDEX "consent_records_user_id_kind_idx" ON "consent_records"("user_id", "kind");

-- CreateIndex
CREATE INDEX "access_logs_at_idx" ON "access_logs"("at");

-- CreateIndex
CREATE INDEX "access_logs_ref_id_idx" ON "access_logs"("ref_id");

-- CreateIndex
CREATE INDEX "stored_files_owner_id_idx" ON "stored_files"("owner_id");

-- CreateIndex
CREATE INDEX "stored_files_purpose_created_at_idx" ON "stored_files"("purpose", "created_at");

-- AddForeignKey
ALTER TABLE "user_profiles" ADD CONSTRAINT "user_profiles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "role_permissions" ADD CONSTRAINT "role_permissions_role_code_fkey" FOREIGN KEY ("role_code") REFERENCES "roles"("code") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "role_permissions" ADD CONSTRAINT "role_permissions_permission_code_fkey" FOREIGN KEY ("permission_code") REFERENCES "permissions"("code") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_roles" ADD CONSTRAINT "user_roles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_roles" ADD CONSTRAINT "user_roles_role_code_fkey" FOREIGN KEY ("role_code") REFERENCES "roles"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_sessions" ADD CONSTRAINT "user_sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "verification_codes" ADD CONSTRAINT "verification_codes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "invitations" ADD CONSTRAINT "invitations_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_addresses" ADD CONSTRAINT "user_addresses_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_addresses" ADD CONSTRAINT "user_addresses_village_id_fkey" FOREIGN KEY ("village_id") REFERENCES "villages"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "organizations" ADD CONSTRAINT "organizations_parent_id_fkey" FOREIGN KEY ("parent_id") REFERENCES "organizations"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "organization_members" ADD CONSTRAINT "organization_members_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "organization_members" ADD CONSTRAINT "organization_members_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "districts" ADD CONSTRAINT "districts_region_code_fkey" FOREIGN KEY ("region_code") REFERENCES "regions"("code") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "villages" ADD CONSTRAINT "villages_district_code_fkey" FOREIGN KEY ("district_code") REFERENCES "districts"("code") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "service_areas" ADD CONSTRAINT "service_areas_district_code_fkey" FOREIGN KEY ("district_code") REFERENCES "districts"("code") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "service_areas" ADD CONSTRAINT "service_areas_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_facilities" ADD CONSTRAINT "waste_facilities_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_items" ADD CONSTRAINT "waste_items_category_code_fkey" FOREIGN KEY ("category_code") REFERENCES "waste_categories"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_classifications" ADD CONSTRAINT "waste_classifications_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_category_code_fkey" FOREIGN KEY ("category_code") REFERENCES "waste_categories"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_village_id_fkey" FOREIGN KEY ("village_id") REFERENCES "villages"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_classification_id_fkey" FOREIGN KEY ("classification_id") REFERENCES "waste_classifications"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_report_id_fkey" FOREIGN KEY ("report_id") REFERENCES "waste_reports"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_requests_schedule_id_fkey" FOREIGN KEY ("schedule_id") REFERENCES "pickup_schedules"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_request_images" ADD CONSTRAINT "pickup_request_images_pickup_id_fkey" FOREIGN KEY ("pickup_id") REFERENCES "pickup_requests"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_schedules" ADD CONSTRAINT "pickup_schedules_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_schedules" ADD CONSTRAINT "pickup_schedules_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_schedules" ADD CONSTRAINT "pickup_schedules_vehicle_id_fkey" FOREIGN KEY ("vehicle_id") REFERENCES "vehicles"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_assignments" ADD CONSTRAINT "pickup_assignments_pickup_id_fkey" FOREIGN KEY ("pickup_id") REFERENCES "pickup_requests"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_assignments" ADD CONSTRAINT "pickup_assignments_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_assignments" ADD CONSTRAINT "pickup_assignments_vehicle_id_fkey" FOREIGN KEY ("vehicle_id") REFERENCES "vehicles"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_status_logs" ADD CONSTRAINT "pickup_status_logs_pickup_id_fkey" FOREIGN KEY ("pickup_id") REFERENCES "pickup_requests"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_ratings" ADD CONSTRAINT "pickup_ratings_pickup_id_fkey" FOREIGN KEY ("pickup_id") REFERENCES "pickup_requests"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "pickup_ratings" ADD CONSTRAINT "pickup_ratings_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_reports" ADD CONSTRAINT "waste_reports_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_reports" ADD CONSTRAINT "waste_reports_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_reports" ADD CONSTRAINT "waste_reports_village_id_fkey" FOREIGN KEY ("village_id") REFERENCES "villages"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_report_images" ADD CONSTRAINT "waste_report_images_report_id_fkey" FOREIGN KEY ("report_id") REFERENCES "waste_reports"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "employees" ADD CONSTRAINT "employees_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "employees" ADD CONSTRAINT "employees_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "employee_schedules" ADD CONSTRAINT "employee_schedules_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "employee_locations" ADD CONSTRAINT "employee_locations_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "vehicles" ADD CONSTRAINT "vehicles_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "vehicle_assignments" ADD CONSTRAINT "vehicle_assignments_vehicle_id_fkey" FOREIGN KEY ("vehicle_id") REFERENCES "vehicles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "vehicle_assignments" ADD CONSTRAINT "vehicle_assignments_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "employee_task_logs" ADD CONSTRAINT "employee_task_logs_employee_id_fkey" FOREIGN KEY ("employee_id") REFERENCES "employees"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ai_recommendations" ADD CONSTRAINT "ai_recommendations_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_banks" ADD CONSTRAINT "waste_banks_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_bank_operators" ADD CONSTRAINT "waste_bank_operators_bank_id_fkey" FOREIGN KEY ("bank_id") REFERENCES "waste_banks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_prices" ADD CONSTRAINT "waste_prices_bank_id_fkey" FOREIGN KEY ("bank_id") REFERENCES "waste_banks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_prices" ADD CONSTRAINT "waste_prices_item_code_fkey" FOREIGN KEY ("item_code") REFERENCES "waste_items"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_prices" ADD CONSTRAINT "waste_prices_category_code_fkey" FOREIGN KEY ("category_code") REFERENCES "waste_categories"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_bank_customers" ADD CONSTRAINT "waste_bank_customers_bank_id_fkey" FOREIGN KEY ("bank_id") REFERENCES "waste_banks"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_bank_customers" ADD CONSTRAINT "waste_bank_customers_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_deposits" ADD CONSTRAINT "waste_deposits_bank_id_fkey" FOREIGN KEY ("bank_id") REFERENCES "waste_banks"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_deposits" ADD CONSTRAINT "waste_deposits_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "waste_bank_customers"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_deposits" ADD CONSTRAINT "waste_deposits_item_code_fkey" FOREIGN KEY ("item_code") REFERENCES "waste_items"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_deposits" ADD CONSTRAINT "waste_deposits_category_code_fkey" FOREIGN KEY ("category_code") REFERENCES "waste_categories"("code") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "waste_transactions" ADD CONSTRAINT "waste_transactions_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "waste_bank_customers"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "notification_preferences" ADD CONSTRAINT "notification_preferences_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "device_tokens" ADD CONSTRAINT "device_tokens_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "consent_records" ADD CONSTRAINT "consent_records_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Aturan yang dijaga database sendiri, apa pun yang dikirim aplikasi.
ALTER TABLE "pickup_requests" ADD CONSTRAINT "pickup_coord" CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180),
  ADD CONSTRAINT "pickup_volume" CHECK (volume_liters > 0 AND estimated_kg >= 0 AND (actual_kg IS NULL OR actual_kg >= 0));
ALTER TABLE "waste_reports" ADD CONSTRAINT "report_coord" CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180);
ALTER TABLE "pickup_ratings" ADD CONSTRAINT "rating_stars" CHECK (stars BETWEEN 1 AND 5);
ALTER TABLE "waste_bank_customers" ADD CONSTRAINT "balance_not_negative" CHECK (balance >= 0);
-- Nilai rupiah setoran hanya boleh ada bila berat timbangan sudah ada.
ALTER TABLE "waste_deposits" ADD CONSTRAINT "amount_needs_scale" CHECK (amount IS NULL OR (actual_kg > 0 AND price_per_kg IS NOT NULL));
ALTER TABLE "waste_prices" ADD CONSTRAINT "price_not_negative" CHECK (price_per_kg >= 0);
ALTER TABLE "vehicles" ADD CONSTRAINT "vehicle_capacity" CHECK (capacity_liters > 0 AND capacity_kg > 0);
