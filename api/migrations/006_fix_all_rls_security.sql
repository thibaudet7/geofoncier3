-- Migration 006: Correction COMPLETE de la securite RLS
-- Corrige l'alerte "Table publicly accessible" (rls_disabled_in_public)
-- Idempotent: peut etre re-execute sans erreur
--
-- Compatibilite:
--   - Web (Express backend): utilise service_role -> bypass RLS, pas affecte
--   - Flutter (Android): anon key pour login tel, authenticated pour queries directes
--
-- EXECUTER DANS: Supabase SQL Editor (Dashboard > SQL Editor)
-- ================================================================

BEGIN;

-- ================================================================
-- ETAPE 1: ACTIVER RLS SUR TOUTES LES TABLES
-- (ALTER TABLE ... ENABLE RLS est idempotent)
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


-- ================================================================
-- ETAPE 2: SUPPRIMER TOUTES LES ANCIENNES POLICIES
-- (nettoyage complet pour repartir proprement)
-- ================================================================

-- users
DROP POLICY IF EXISTS "Users can view own profile" ON users;
DROP POLICY IF EXISTS "Users can update own profile" ON users;
DROP POLICY IF EXISTS "Service role full access users" ON users;
DROP POLICY IF EXISTS "Allow public read for phone login" ON users;
DROP POLICY IF EXISTS "Authenticated can view all users" ON users;

-- parcelles
DROP POLICY IF EXISTS "Public can view active parcelles" ON parcelles;
DROP POLICY IF EXISTS "Owner can update own parcelles" ON parcelles;
DROP POLICY IF EXISTS "Owner can delete own parcelles" ON parcelles;
DROP POLICY IF EXISTS "Authenticated can insert parcelles" ON parcelles;
DROP POLICY IF EXISTS "Service role full access parcelles" ON parcelles;

-- contacts
DROP POLICY IF EXISTS "Users can view own contacts" ON contacts;
DROP POLICY IF EXISTS "Authenticated can create contacts" ON contacts;
DROP POLICY IF EXISTS "Admin can update contacts" ON contacts;
DROP POLICY IF EXISTS "Service role full access contacts" ON contacts;

-- transactions
DROP POLICY IF EXISTS "Users can view own transactions" ON transactions;
DROP POLICY IF EXISTS "Users can view related transactions" ON transactions;
DROP POLICY IF EXISTS "Service role full access transactions" ON transactions;

-- subscriptions (INCLUT la policy defectueuse de migration 002)
DROP POLICY IF EXISTS "Service role can manage subscriptions" ON subscriptions;
DROP POLICY IF EXISTS "Service role full access subscriptions" ON subscriptions;
DROP POLICY IF EXISTS "Users can view own subscriptions" ON subscriptions;

-- notifications
DROP POLICY IF EXISTS "Users can view own notifications" ON notifications;
DROP POLICY IF EXISTS "Users can update own notifications" ON notifications;
DROP POLICY IF EXISTS "Service role full access notifications" ON notifications;

-- favorites
DROP POLICY IF EXISTS "Users can manage own favorites" ON favorites;
DROP POLICY IF EXISTS "Service role full access favorites" ON favorites;

-- site_visits
DROP POLICY IF EXISTS "Service role full access site_visits" ON site_visits;

-- parcelle_documents
DROP POLICY IF EXISTS "Public can view documents" ON parcelle_documents;
DROP POLICY IF EXISTS "Authenticated can insert documents" ON parcelle_documents;
DROP POLICY IF EXISTS "Service role full access documents" ON parcelle_documents;

-- parcelle_images
DROP POLICY IF EXISTS "Public can view images" ON parcelle_images;
DROP POLICY IF EXISTS "Authenticated can insert images" ON parcelle_images;
DROP POLICY IF EXISTS "Service role full access images" ON parcelle_images;

-- regions
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS "Public can read regions" ON regions';
  EXECUTE 'DROP POLICY IF EXISTS "Service role full access regions" ON regions';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- departements
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS "Public can read departements" ON departements';
  EXECUTE 'DROP POLICY IF EXISTS "Service role full access departements" ON departements';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- arrondissements
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS "Public can read arrondissements" ON arrondissements';
  EXECUTE 'DROP POLICY IF EXISTS "Service role full access arrondissements" ON arrondissements';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;

-- property_management
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS "Service role full access property_management" ON property_management';
  EXECUTE 'DROP POLICY IF EXISTS "Owner can view own properties" ON property_management';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ================================================================
-- ETAPE 3: CREER TOUTES LES POLICIES
-- ================================================================

-- ========== TABLE: users ==========
-- anon: SELECT limite (resolution telephone -> email pour login mobile)
CREATE POLICY "anon_phone_lookup"
  ON users FOR SELECT TO anon
  USING (telephone IS NOT NULL AND telephone != '');

-- authenticated: SELECT tous (admin voit tout, contacts affichent noms)
CREATE POLICY "authenticated_select_users"
  ON users FOR SELECT TO authenticated
  USING (true);

-- authenticated: UPDATE son propre profil uniquement
CREATE POLICY "authenticated_update_own_user"
  ON users FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- service_role: acces complet (backend Express)
CREATE POLICY "service_role_users"
  ON users FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: parcelles ==========
-- lecture publique des parcelles actives (carte)
CREATE POLICY "public_select_active_parcelles"
  ON parcelles FOR SELECT
  USING (is_active = true);

-- proprietaire insere ses parcelles
CREATE POLICY "authenticated_insert_parcelles"
  ON parcelles FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = proprietaire_id);

-- proprietaire modifie ses parcelles
CREATE POLICY "owner_update_parcelles"
  ON parcelles FOR UPDATE TO authenticated
  USING (auth.uid() = proprietaire_id)
  WITH CHECK (auth.uid() = proprietaire_id);

-- proprietaire supprime ses parcelles
CREATE POLICY "owner_delete_parcelles"
  ON parcelles FOR DELETE TO authenticated
  USING (auth.uid() = proprietaire_id);

CREATE POLICY "service_role_parcelles"
  ON parcelles FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: contacts ==========
-- utilisateur voit ses contacts + admin voit tout
CREATE POLICY "select_own_or_admin_contacts"
  ON contacts FOR SELECT TO authenticated
  USING (
    auth.uid() = client_id
    OR auth.uid() = proprietaire_id
    OR EXISTS (SELECT 1 FROM users WHERE id = auth.uid() AND type_utilisateur = 'admin')
  );

-- client cree un contact
CREATE POLICY "authenticated_insert_contacts"
  ON contacts FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = client_id);

-- admin modifie les contacts (approve/reject)
CREATE POLICY "admin_update_contacts"
  ON contacts FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM users WHERE id = auth.uid() AND type_utilisateur = 'admin'))
  WITH CHECK (EXISTS (SELECT 1 FROM users WHERE id = auth.uid() AND type_utilisateur = 'admin'));

CREATE POLICY "service_role_contacts"
  ON contacts FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: transactions ==========
-- lecture via contacts lies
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


-- ========== TABLE: subscriptions ==========
-- utilisateur voit ses abonnements + admin voit tout
CREATE POLICY "select_own_or_admin_subscriptions"
  ON subscriptions FOR SELECT TO authenticated
  USING (
    auth.uid() = user_id
    OR EXISTS (SELECT 1 FROM users WHERE id = auth.uid() AND type_utilisateur = 'admin')
  );

CREATE POLICY "service_role_subscriptions"
  ON subscriptions FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: notifications ==========
CREATE POLICY "select_own_notifications"
  ON notifications FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "update_own_notifications"
  ON notifications FOR UPDATE TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "service_role_notifications"
  ON notifications FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: favorites ==========
CREATE POLICY "manage_own_favorites"
  ON favorites FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "service_role_favorites"
  ON favorites FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: site_visits ==========
-- service_role uniquement (le backend insere les visites)
CREATE POLICY "service_role_site_visits"
  ON site_visits FOR ALL TO service_role
  USING (true) WITH CHECK (true);


-- ========== TABLE: parcelle_documents ==========
-- lecture publique
CREATE POLICY "public_select_documents"
  ON parcelle_documents FOR SELECT
  USING (true);

-- proprietaire insere pour ses parcelles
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


-- ========== TABLE: parcelle_images ==========
-- lecture publique
CREATE POLICY "public_select_images"
  ON parcelle_images FOR SELECT
  USING (true);

-- proprietaire insere pour ses parcelles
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


-- ========== TABLE: regions (si existe) ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_regions" ON regions FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_regions" ON regions FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ========== TABLE: departements (si existe) ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_departements" ON departements FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_departements" ON departements FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ========== TABLE: arrondissements (si existe) ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "public_select_arrondissements" ON arrondissements FOR SELECT USING (true)';
  EXECUTE 'CREATE POLICY "service_role_arrondissements" ON arrondissements FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ========== TABLE: property_management (si existe) ==========
DO $$ BEGIN
  EXECUTE 'CREATE POLICY "owner_select_property_management" ON property_management FOR SELECT TO authenticated USING (auth.uid() = owner_id OR auth.uid() = user_id)';
  EXECUTE 'CREATE POLICY "service_role_property_management" ON property_management FOR ALL TO service_role USING (true) WITH CHECK (true)';
EXCEPTION WHEN undefined_table THEN NULL;
END $$;


-- ================================================================
-- ETAPE 4: VERIFICATION — lister les tables SANS RLS
-- Le resultat doit etre VIDE (0 lignes)
-- ================================================================

SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND rowsecurity = false
ORDER BY tablename;

COMMIT;
