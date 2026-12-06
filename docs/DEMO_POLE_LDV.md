# Démo Summer Hunter : service carrières du Pôle Léonard de Vinci

Format : démo seule, 5 minutes, sur tes vraies données, avec un parcours fixé à l'avance.
Objectif : qu'il veuille une version pour les étudiants du Pôle, pas qu'il achète ton outil perso.

## Préparation (20 min, la veille ou 1 h avant)

1. **Réseau** : partage de connexion de ton téléphone. Les réseaux filtrés (AF, peut-être celui de l'école) bloquent Telegram et Tailscale, et la Mini App reste blanche.
2. **Vérifier** : `tailscale status` affiche en ligne, la Mini App s'ouvre et le CRM `localhost:3000` est connecté.
3. **Pré-générer un CV** pour une offre du Top (un build prend du temps). Le garder ouvert dans l'onglet CV avec son mail.
4. **Choisir l'offre vitrine** : une offre en tête du Top, avec un score lisible (ex. Agoda Bangkok).
5. **Fermer** les onglets sensibles : Réseau dans la Mini App, Outreach et Networking dans le CRM, le chat Telegram (ouvrir la Mini App directement).

## Écrans à NE PAS ouvrir

- Onglet **Réseau** (Mini App) : noms de vraies personnes contactées.
- CRM **Outreach**, **Networking**, fiche contact : coordonnées de tiers.
- Fiche candidature avec **mails reçus** : textes de recruteurs, refus.
- Fenêtre **E-mail et mot de passe des comptes**.
- Le chat Telegram lui-même (autres messages, codes de sécurité).

## Déroulé (5 min)

**0. Accroche (30 s)**
« Un étudiant qui cherche un stage à l'étranger passe des soirées à fouiller 50 sites, adapte son CV à la main et perd le fil de ses candidatures. J'ai automatisé tout ça pour moi. Voilà ce que ça donne après 6 semaines. »

**1. Les offres du matin (1 min) : Mini App, onglet Top**
- Montrer le classement et les puces de région.
- Ouvrir l'offre vitrine : score, pourquoi elle colle au profil, dates et gratification lues dans l'annonce.
- Phrase clé : « Chaque nuit, il collecte sur 82 sources, 170 entreprises, et ne garde que ce qui correspond à mon profil et à mes dates. »

**2. Le CV et le mail adaptés (1 min 30) : onglet CV**
- Ouvrir le CV pré-généré : adapté à l'offre, et rien d'inventé (seulement des faits validés).
- Bouton « Générer le mail de candidature » : copié en un geste.
- Phrase clé : « 63 versions de CV générées, toutes à partir de faits que j'ai validés. Si une compétence demandée manque, l'outil me le signale au lieu de l'inventer. »

**3. La candidature (45 s) : fiche offre, « 🤖 Postuler pour moi »**
- NE PAS lancer en direct. Expliquer sur une candidature déjà envoyée (Agoda, 22 nov.).
- Phrase clé : « Il remplit les formulaires Greenhouse, Lever, Ashby et Workday. Le clic final reste toujours à l'étudiant. »

**4. Le suivi (1 min) : CRM, pages Pipeline puis Analytics**
- Pipeline : 41 postulées, 20 en préparation, 9 refus détectés automatiquement dans les mails.
- Phrase clé : « Je n'ai jamais mis à jour un statut à la main. »

**5. Ce que ça peut devenir pour le Pôle (45 s)**
- Pour l'étudiant : le même outil, branché sur son propre profil.
- Pour le service carrières : une vue d'ensemble (qui cherche, où, quels retards, quelles entreprises prennent des stagiaires du Pôle).
- Être honnête : « Aujourd'hui c'est un outil mono-utilisateur qui tourne pour moi. La version école est à construire, idéalement avec un pilote sur un petit groupe. »
- **La demande** : « Est-ce qu'on pourrait tester avec 10 à 20 étudiants de A4/A5 sur la saison de stage 2027 ? »

## Questions probables

- **Coût ?** Modèles locaux pour l'essentiel. Environ 6 $ de modèles payants depuis le 15 nov., plafonné à 25 $/mois.
- **Données personnelles / RGPD ?** Tout tourne sur ma machine aujourd'hui. Une version école demanderait un hébergement et un cadre RGPD, à définir avec la DSI.
- **LinkedIn ?** Pas de scraping de compte. Sources publiques uniquement (ATS, pages carrières).
- **Ça marche ?** 41 candidatures envoyées, suivi automatique des réponses. Pas encore de chiffres sur le taux d'entretien : ne pas en inventer.
