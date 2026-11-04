-- Migration 007: Corriger la recursion infinie RLS
-- Probleme: les policies de contacts/subscriptions font
--   EXISTS (SELECT 1 FROM users WHERE ...)
-- ce qui re-declenche les policies sur users => boucle infinie
--
-- Solution: fonction SECURITY DEFINER pour le check admin
-- (s'execute avec les privileges du owner => bypasse RLS sur users)
--
-- EXECUTER DANS: Supabase SQL Editor

BEGIN;

-- ================================================================
-- ETAPE 1: Supprimer TOUTES les policies existantes sur les tables publiques
-- (nettoyage complet, y compris policies inconnues/residuelles)
-- ================================================================

DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT policyname, tablename
    FROM pg_policies
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', r.policyname, r.tablename);
  END LOOP;
END $$;


-- ================================================================
-- ETAPE 2: Fonction SECURITY DEFINER pour le check admin
-- Bypasse RLS sur users => pas de recursion
-- ================================================================

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
STABLE
AS $$
  SELECT EXISTS (
    SELECT 1 FROM users
    WHERE id = auth.uid()
    AND type_utilisateur = 'admin'
  );
$$;


-- ================================================================
-- ETAPE 3: S'assurer que RLS est actif partout
-- ================================================================

ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE parcelles ENABLE ROW LEVEL SECURITY;
ALTER TABLE contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE site_visits ENABLE ROW LEVEL SECURITY;
ALTER TABLE parcelle_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE parcelle_images ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE regions ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE departements ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE arrondissements ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE property_management ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE pricing_tiers ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

DO $$ BEGIN
  EXECUTE 'ALTER TABLE system_logs ENABLE ROW LEVEL SECURITY';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ================================================================
-- ETAPE 4: RECREER TOUTES LES POLICIES
-- Utilise is_admin() au lieu de EXISTS(SELECT FROM users) partout
-- ================================================================

-- ========== users ==========
-- anon: resolution telephone pour login mobile
CREATE POLICY "anon_phone_lookup"
  ON users FOR SELECT TO anon
  USING (telephone IS NOT NULL AND telephone != '');

-- authenticated: lecture de tous les profils
CREATE POLICY "authenticated_select_users"
  ON users FOR SELECT TO authenticated
  USING (true);

-- authenticated: modifier son propre profil
CREATE POLICY "authenticated_update_own_user"
  ON users FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- service_role: acces complet (backend Express)
CREATE POLICY "service_role_users"
  ON users FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== parcelles ==========
CREATE POLICY "public_select_active_parcelles"
  ON parcelles FOR SELECT
  USING (is_active = true);

CREATE POLICY "authenticated_insert_parcelles"
  ON parcelles FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = proprietaire_id);

CREATE POLICY "owner_update_parcelles"
  ON parcelles FOR UPDATE TO authenticated
  USING (auth.uid() = proprietaire_id)
  WITH CHECK (auth.uid() = proprietaire_id);

CREATE POLICY "owner_delete_parcelles"
  ON parcelles FOR DELETE TO authenticated
  USING (auth.uid() = proprietaire_id);

CREATE POLICY "service_role_parcelles"
  ON parcelles FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== contacts ==========
-- SELECT: propres contacts OU admin (via is_admin())
CREATE POLICY "select_contacts"
  ON contacts FOR SELECT TO authenticated
  USING (
    auth.uid() = client_id
    OR auth.uid() = proprietaire_id
    OR public.is_admin()
  );

CREATE POLICY "authenticated_insert_contacts"
  ON contacts FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = client_id);

-- UPDATE: admin uniquement (via is_admin())
CREATE POLICY "admin_update_contacts"
  ON contacts FOR UPDATE TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

CREATE POLICY "service_role_contacts"
  ON contacts FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== transactions ==========
CREATE POLICY "select_related_transactions"
  ON transactions FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM contacts c
      WHERE c.id = contact_id
      AND (c.client_id = auth.uid() OR c.proprietaire_id = auth.uid())
    )
  );

CREATE POLICY "service_role_transactions"
  ON transactions FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== subscriptions ==========
-- SELECT: propres abonnements OU admin (via is_admin())
CREATE POLICY "select_subscriptions"
  ON subscriptions FOR SELECT TO authenticated
  USING (
    auth.uid() = user_id
    OR public.is_admin()
  );

CREATE POLICY "service_role_subscriptions"
  ON subscriptions FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== notifications ==========
CREATE POLICY "select_own_notifications"
  ON notifications FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "update_own_notifications"
  ON notifications FOR UPDATE TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "service_role_notifications"
  ON notifications FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== favorites ==========
CREATE POLICY "manage_own_favorites"
  ON favorites FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "service_role_favorites"
  ON favorites FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== site_visits ==========
CREATE POLICY "service_role_site_visits"
  ON site_visits FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== parcelle_documents ==========
CREATE POLICY "public_select_documents"
  ON parcelle_documents FOR SELECT
  USING (true);

CREATE POLICY "owner_insert_documents"
  ON parcelle_documents FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM parcelles
      WHERE parcelles.id = parcelle_id
      AND parcelles.proprietaire_id = auth.uid()
    )
  );

CREATE POLICY "service_role_documents"
  ON parcelle_documents FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== parcelle_images ==========
CREATE POLICY "public_select_images"
  ON parcelle_images FOR SELECT
  USING (true);

CREATE POLICY "owner_insert_images"
  ON parcelle_images FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM parcelles
      WHERE parcelles.id = parcelle_id
      AND parcelles.proprietaire_id = auth.uid()
    )
  );

CREATE POLICY "service_role_images"
  ON parcelle_images FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== regions ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_regions" ON regions FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_regions" ON regions FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- ========== departements ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_departements" ON departements FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_departements" ON departements FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- ========== arrondissements ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_arrondissements" ON arrondissements FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_arrondissements" ON arrondissements FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- ========== property_management ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "owner_select_property_management" ON property_management FOR SELECT TO authenticated USING (auth.uid() = owner_id OR auth.uid() = user_id)';
  EXECUTE 'CREATE POLICY "service_role_property_management" ON property_management FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- ========== pricing_tiers ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "service_role_pricing_tiers" ON pricing_tiers FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- ========== system_logs ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "service_role_system_logs" ON system_logs FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ================================================================
-- ETAPE 5: VERIFICATION
-- ================================================================

-- Tables sans RLS (doit retourner UNIQUEMENT spatial_ref_sys)
SELECT 'TABLES SANS RLS:' as check_type, tablename
FROM pg_tables
WHERE schemaname = 'public' AND rowsecurity = false
ORDER BY tablename;

-- Nombre de policies par table (pour verification)
SELECT 'POLICIES COUNT:' as check_type, tablename, count(*) as nb_policies
FROM pg_policies
WHERE schemaname = 'public'
GROUP BY tablename
ORDER BY tablename;

COMMIT;
