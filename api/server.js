// api/server.js - VERSION VERCEL COMPATIBLE
const express = require('express')
const cors = require('cors')
const path = require('path')
const rateLimit = require('express-rate-limit')
require('dotenv').config({ path: path.join(__dirname, '../.env') })

const app = express()
const PORT = process.env.PORT || 3000

// CORS - restreint aux origines autorisées
const allowedOrigins = [
    process.env.APP_URL,
    process.env.CORS_ORIGIN,
    'https://www.geofoncier.store',
    'https://geofoncier.store',
    'https://geofoncier.vercel.app'
].filter(Boolean)

app.use(cors({
    origin: function (origin, callback) {
        if (!origin || allowedOrigins.includes(origin)) {
            callback(null, true)
        } else {
            callback(null, false)
        }
    },
    credentials: true,
    methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'X-Requested-With']
}))

// Rate limiting
const globalLimiter = rateLimit({
    windowMs: 60 * 1000,
    max: 200,
    message: { success: false, error: 'Trop de requêtes. Réessayez dans une minute.' },
    standardHeaders: true,
    legacyHeaders: false
})
app.use(globalLimiter)

const authLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 10,
    message: { success: false, error: 'Trop de tentatives. Réessayez dans 15 minutes.' },
    skipSuccessfulRequests: true
})

const registerLimiter = rateLimit({
    windowMs: 60 * 60 * 1000,
    max: 5,
    message: { success: false, error: 'Trop de créations de compte. Réessayez dans une heure.' }
})

// Headers de sécurité
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('X-Frame-Options', 'DENY')
    res.setHeader('X-XSS-Protection', '1; mode=block')
    res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
    res.removeHeader('X-Powered-By')
    next()
})

// Appliquer rate limiting auth
app.use('/api/auth/login', authLimiter)
app.use('/api/auth/register', registerLimiter)
app.use('/api/auth/forgot-password', authLimiter)

// Parsing
app.use(express.json({ limit: '10mb' }))
app.use(express.urlencoded({ extended: true, limit: '10mb' }))

// Fichiers statiques (exclure api/ du static serving)
app.use('/public', express.static(path.join(__dirname, '../public')))
app.use(express.static(path.join(__dirname, '../'), {
    index: 'index.html',
    dotfiles: 'ignore'
}))
if (!process.env.VERCEL) {
    app.use('/uploads', express.static(path.join(__dirname, '../uploads')))
}

// Pages légales (URLs publiques requises par le Play Store)
const legalPageStyle = `
  <style>
    body{font-family:system-ui,-apple-system,sans-serif;max-width:700px;margin:0 auto;padding:2rem 1rem;color:#333;line-height:1.7;font-size:0.95rem}
    h1{color:#1a3a5c;border-bottom:2px solid #3498db;padding-bottom:0.5rem}
    h2{color:#2c3e50;margin-top:1.5rem}
    a{color:#3498db}
    .contact{background:#f0f4f8;padding:1rem;border-radius:8px;margin-top:1.5rem}
  </style>`

app.get('/politique-confidentialite', (req, res) => {
    res.send(`<!DOCTYPE html><html lang="fr"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0"><title>Politique de confidentialité — GéoFoncier</title>${legalPageStyle}</head><body>
    <h1>Politique de confidentialité</h1>
    <p><em>Dernière mise à jour : Septembre 2026</em></p>
    <h2>1. Collecte des données</h2>
    <p>Nous collectons les données suivantes lors de l'inscription : nom complet, email, téléphone, type et numéro de pièce d'identité, localisation. Ces données sont nécessaires au fonctionnement du service.</p>
    <h2>2. Utilisation des données</h2>
    <p>Vos données sont utilisées pour :</p>
    <ul>
      <li>Gérer votre compte et authentification</li>
      <li>Permettre la mise en relation acheteur-vendeur (après approbation admin)</li>
      <li>Traiter les paiements via Flutterwave</li>
      <li>Vous envoyer des notifications relatives à votre compte</li>
    </ul>
    <h2>3. Partage des données</h2>
    <p>Vos coordonnées ne sont transmises à un tiers qu'après votre consentement explicite (demande de contact approuvée par l'administrateur). Nous ne vendons jamais vos données personnelles.</p>
    <h2>4. Stockage et sécurité</h2>
    <p>Les données sont stockées sur des serveurs sécurisés (Supabase). Les mots de passe sont chiffrés. L'accès aux données est protégé par authentification JWT.</p>
    <h2>5. Vos droits</h2>
    <p>Conformément à la réglementation, vous disposez d'un droit d'accès, de rectification et de suppression de vos données. Contactez-nous à <a href="mailto:monvillage.cm@gmail.com">monvillage.cm@gmail.com</a> pour exercer ces droits.</p>
    <h2>6. Cookies</h2>
    <p>L'application utilise le stockage local (localStorage) pour maintenir votre session de connexion. Aucun cookie tiers n'est utilisé à des fins publicitaires.</p>
    <div class="contact"><strong>Contact :</strong> monvillage.cm@gmail.com | +237 621 703 945</div>
    </body></html>`)
})

app.get('/suppression-compte', (req, res) => {
    res.send(`<!DOCTYPE html><html lang="fr"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0"><title>Suppression de compte — GéoFoncier</title>${legalPageStyle}</head><body>
    <h1>Suppression de compte et des données</h1>
    <p><em>Dernière mise à jour : Septembre 2026</em></p>
    <h2>Supprimer votre compte</h2>
    <p>Vous pouvez demander la suppression complète de votre compte GéoFoncier à tout moment. Pour ce faire :</p>
    <ol>
      <li>Envoyez un email à <a href="mailto:monvillage.cm@gmail.com">monvillage.cm@gmail.com</a> avec l'objet <strong>« Suppression de compte »</strong></li>
      <li>Indiquez l'adresse email ou le numéro de téléphone associé à votre compte</li>
      <li>Votre demande sera traitée dans un délai de <strong>7 jours ouvrables</strong></li>
    </ol>
    <h2>Données supprimées</h2>
    <p>Lors de la suppression de votre compte, les données suivantes seront définitivement effacées :</p>
    <ul>
      <li>Vos informations personnelles (nom, email, téléphone, pièce d'identité)</li>
      <li>Vos parcelles enregistrées et documents associés</li>
      <li>Vos photos de terrain</li>
      <li>Vos demandes de contact et notifications</li>
      <li>Votre historique d'abonnement</li>
    </ul>
    <h2>Données conservées</h2>
    <p>Conformément à nos obligations légales, les enregistrements de transactions financières peuvent être conservés pendant une durée maximale de 5 ans après la suppression du compte.</p>
    <div class="contact"><strong>Contact :</strong> monvillage.cm@gmail.com | +237 621 703 945</div>
    </body></html>`)
})

app.get('/suppression-donnees', (req, res) => {
    res.send(`<!DOCTYPE html><html lang="fr"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0"><title>Suppression de données — GéoFoncier</title>${legalPageStyle}</head><body>
    <h1>Demande de suppression de données</h1>
    <p><em>Dernière mise à jour : Septembre 2026</em></p>
    <h2>Supprimer certaines données</h2>
    <p>Si vous souhaitez supprimer certaines données de votre compte sans fermer le compte entièrement, vous pouvez en faire la demande :</p>
    <ol>
      <li>Envoyez un email à <a href="mailto:monvillage.cm@gmail.com">monvillage.cm@gmail.com</a> avec l'objet <strong>« Suppression de données »</strong></li>
      <li>Précisez les données que vous souhaitez supprimer (parcelles, documents, photos, informations personnelles spécifiques)</li>
      <li>Votre demande sera traitée dans un délai de <strong>7 jours ouvrables</strong></li>
    </ol>
    <h2>Données pouvant être supprimées sur demande</h2>
    <ul>
      <li>Parcelles enregistrées et leurs documents</li>
      <li>Photos de terrain</li>
      <li>Historique de notifications</li>
      <li>Demandes de contact</li>
    </ul>
    <h2>Suppression complète du compte</h2>
    <p>Pour supprimer l'intégralité de vos données et votre compte, rendez-vous sur notre page <a href="/suppression-compte">Suppression de compte</a>.</p>
    <div class="contact"><strong>Contact :</strong> monvillage.cm@gmail.com | +237 621 703 945</div>
    </body></html>`)
})

// Visit tracking (fire-and-forget on page load)
app.use((req, res, next) => {
    if (req.method === 'GET' && (req.path === '/' || req.path === '/index.html')) {
        const { supabase: sb } = require('./supabase-config')
        sb.from('site_visits').insert([{
            visitor_ip: req.headers['x-forwarded-for'] || req.ip,
            user_agent: req.headers['user-agent'],
            path: req.path
        }]).then(() => {}).catch(() => {})
    }
    next()
})

// POST /api/visits/track - explicit visit tracking from frontend
app.post('/api/visits/track', (req, res) => {
    const { supabase: sb } = require('./supabase-config')
    sb.from('site_visits').insert([{
        visitor_ip: req.headers['x-forwarded-for'] || req.ip,
        user_agent: req.headers['user-agent'],
        path: req.body?.path || '/'
    }]).then(() => {}).catch(() => {})
    res.json({ success: true })
})

// Route de diagnostic
app.get('/api/health', (req, res) => {
    res.json({
        success: true,
        status: 'OK',
        timestamp: new Date().toISOString(),
        version: '1.0.2'
    })
})

// Chargement des routes - imports statiques pour le bundler Vercel
const routeErrors = []

function mountRoute(router, mountPath, name) {
    if (router && typeof router === 'function') {
        app.use(mountPath, router)
        console.log(`✅ ${name} chargé`)
    } else {
        routeErrors.push(`${name}: not a valid router (type: ${typeof router})`)
    }
}

try { mountRoute(require('./routes/auth'), '/api/auth', 'auth') }
catch (e) { routeErrors.push(`auth: ${e.message}`); console.error('❌ auth:', e.message) }

try { mountRoute(require('./routes/parcelles'), '/api/parcelles', 'parcelles') }
catch (e) { routeErrors.push(`parcelles: ${e.message}`); console.error('❌ parcelles:', e.message) }

try { mountRoute(require('./routes/spatial'), '/api/spatial', 'spatial') }
catch (e) { routeErrors.push(`spatial: ${e.message}`); console.error('❌ spatial:', e.message) }

try { mountRoute(require('./routes/payment'), '/api/payment', 'payment') }
catch (e) { routeErrors.push(`payment: ${e.message}`); console.error('❌ payment:', e.message) }

try { mountRoute(require('./routes/contact'), '/api/contact', 'contact') }
catch (e) { routeErrors.push(`contact: ${e.message}`); console.error('❌ contact:', e.message) }

try { mountRoute(require('./routes/csv'), '/api/csv', 'csv') }
catch (e) { routeErrors.push(`csv: ${e.message}`); console.error('❌ csv:', e.message) }

try { mountRoute(require('./routes/admin'), '/api/admin', 'admin') }
catch (e) { routeErrors.push(`admin: ${e.message}`); console.error('❌ admin:', e.message) }

try { mountRoute(require('./routes/notifications'), '/api/notifications', 'notifications') }
catch (e) { routeErrors.push(`notifications: ${e.message}`); console.error('❌ notifications:', e.message) }

try { mountRoute(require('./routes/favorites'), '/api/favorites', 'favorites') }
catch (e) { routeErrors.push(`favorites: ${e.message}`); console.error('❌ favorites:', e.message) }

// Route de debug (dev uniquement)
if (process.env.NODE_ENV === 'development') {
    app.get('/api/debug', (req, res) => {
        res.json({
            routeErrors,
            routesLoaded: routeErrors.length === 0 ? 'ALL OK' : `${9 - routeErrors.length}/9`,
            loadedAt: new Date().toISOString()
        })
    })
}

// 404 API
app.use('/api/*', (req, res) => {
    res.status(404).json({ success: false, error: `Route non trouvée: ${req.originalUrl}` })
})

// SPA fallback - servir index.html pour toute route non-API
app.get('*', (req, res) => {
    res.sendFile(path.join(__dirname, '../index.html'))
})

// Gestionnaire d'erreurs global
app.use((error, req, res, next) => {
    console.error('Erreur:', error.message)
    res.status(500).json({ success: false, error: 'Erreur interne du serveur' })
})

// Démarrage serveur (hors Vercel)
if (!process.env.VERCEL) {
    if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32) {
        console.error('❌ JWT_SECRET manquant ou trop court (minimum 32 caractères)')
        process.exit(1)
    }

    app.listen(PORT, () => {
        console.log(`🚀 Serveur GéoFoncier démarré sur http://localhost:${PORT}`)
    })
}

module.exports = app
