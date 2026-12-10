# Repas personnalisés (fiches repas)

Un plat repris souvent (menu de restaurant, recette maison) garde une **fiche** : ses glucides, ses photos et l'historique de toutes ses prises. Livré en V1 le 6 décembre 2026, branche `feature/repas-personnalises`. Maquettes : artefact « Diaviz – Repas personnalisés ».

Question de la page fiche : « Que s'est-il passé chaque fois que j'ai pris ce plat ? »

## Règle produit dure

**L'app ne suggère aucune dose.** Une fiche n'a pas de champ dose. Choisir une fiche à la saisie préremplit les glucides, jamais la dose : le champ dose du repas reste vide à chaque fois. La plage des doses affichée sur la page fiche est étiquetée « Historique, pas une consigne ».

## Modèle

| Élément | Rôle |
|---|---|
| `FicheRepas` (`@Model`) | titre, emoji, enseigne, note, glucides par prise, glucides pour 100 g et poids d'une prise (facultatifs, ajoutés le 10 déc. 2026), source des glucides (estimation, valeurs publiées, somme des aliments), URL + extrait + date de consultation si publiées, archivée |
| `PhotoFiche` (`@Model`) | JPEG ≤ 1 600 px (stockage externe), ordre, relation inverse vers la fiche (suppression en cascade) |
| `Repas.idFiche` | fiche dont le repas est une prise (`nil` pour un repas ordinaire). Pas de relation SwiftData : un simple identifiant, comme les autres liens du hub |

Contraintes CloudKit respectées : aucune valeur unique, tout optionnel ou avec défaut, relation photos avec son inverse, photos en `_photos` optionnel privé. **Nouveaux types et champ à déployer sur CloudKit Production** avant la prochaine build TestFlight : `FicheRepas`, `PhotoFiche`, `Repas.idFiche`.

Export/import JSON (`ArchiveDonneesService`) : fiches et photos incluses, `idFiche` des repas aussi. « Tout réinitialiser » supprime fiches et photos objet par objet.

## Saisie

- Segment « Bruts | Produits | **Mes fiches** » (remplace « Mes aliments », jamais branché). La barre de recherche filtre les fiches par titre ou enseigne.
- Ligne : vignette (photo, sinon emoji), titre, enseigne · nombre de prises, glucides. « Nouvelle fiche » en tête. Appui long ou balayage : « Voir la fiche ».
- Toucher une fiche ouvre **la même page qu'un aliment** (révision du 10 déc. 2026, remplace la demi-modale « Cette prise ») : photo de la fiche en tête (photos personnelles d'abord, sinon celle de l'enseigne), bandeau « Valeurs issues de [site de l'enseigne / votre estimation / somme des aliments] — à vérifier » avec le lien de la source, quantité, glucides, **dose par aliment**, note. Préremplie depuis la fiche, **sauf la dose : toujours vide** pour une nouvelle prise, jamais reprise de la fiche ni de l'historique.
- Avec des glucides pour 100 g connus, la prise se saisit en grammes ou en portions du poids de la fiche (poids publié, sinon déduit des glucides par prise). Sans eux, en nombre de prises de « X g de glucides » ; les glucides se retouchent pour cette fois en touchant le chiffre. Ajoute **une seule entrée** au repas en cours ; une prise sans poids est enregistrée à 0 g.
- L'aliment enregistré garde le lien vers sa fiche (code « repas-fiche-<id> », jamais un code-barres) : sa vignette dans le récapitulatif de saisie, le détail du repas et le journal est la première photo de la fiche, lue à l'affichage — rien n'est copié dans l'aliment. Rouvrir le repas rouvre la prise sur la même page. Les prises enregistrées avant cette révision se reconnaissent à leur quantité nulle dans un repas rattaché.
- À l'enregistrement, le repas prend l'`idFiche` de l'entrée (la première s'il y en a plusieurs). Une prise de fiche ne s'ajoute pas aux aliments récents.

## Création et modification d'une fiche

Titre, emoji, enseigne, photos (photothèque et appareil photo), « Glucides par prise », glucides pour 100 g et poids d'une prise (facultatifs), note. Pas de champ dose. Rien n'est écrit avant « Enregistrer » (photos en attente comprises). Retoucher les glucides à la main après des valeurs publiées repasse la source en « Mon estimation ».

## Chercher les valeurs publiées (facultatif)

N'apparaît que si une clé d'API Anthropic est enregistrée (Profil → Repas → « Valeurs publiées des fiches »). La clé vit dans le **Trousseau** de l'iPhone (`WhenUnlockedThisDeviceOnly`) : jamais dans le code, un fichier, `UserDefaults` ou iCloud, jamais réaffichée.

- **Envoyé** : titre, enseigne, pays (France). **Jamais** : glycémie, dose, photo.
- **Modèle** choisi dans Profil → Repas : Haiku 5.5 (`claude-haiku-5-5`, par défaut), Sonnet 5.5 ou Opus 5.5 ; rangé dans `UserDefaults`, comme la clé il est propre à l'iPhone. Repli serveur (`fallbacks`) seulement pour Sonnet et Opus (Haiku 5.5 n'en a pas). Outils `web_search_20260318` / `web_fetch_20260318` ; si l'API les refuse pour le modèle (HTTP 400), une nouvelle tentative avec `web_search_20250305` / `web_fetch_20250910`. Pages lues limitées à 12 000 tokens (`max_content_tokens`).
- Appel REST direct à l'API Messages, outils serveur recherche web (5 utilisations au plus) et lecture web (8 au plus), consigne d'ouvrir la page ou le PDF nutrition officiel plutôt que de multiplier les recherches, reprise automatique sur `pause_turn`, refus traité comme un échec explicite.
- Consigne : seulement les valeurs publiées par l'enseigne elle-même, chacune avec URL et extrait cité ; sinon « introuvable ». Jamais d'estimation.
- **Contrôle dans le code** (`ValidationValeursPubliees`) : une valeur n'est gardée que si son URL figure parmi les pages réellement renvoyées par les outils dans la même réponse (schéma, `www.`, fragment et `/` final ignorés). Sinon elle passe en introuvable, **sans son chiffre**. Le modèle peut inventer une URL ; ce contrôle ne dépend pas de lui.
- Introuvables au format `{nom, raison}` (raison de 80 caractères au plus ; l'ancien format chaîne reste accepté ; textes trop longs coupés à l'affichage). Écartés par le contrôle : raison « Source non consultée ». Limite des outils atteinte (`max_uses_exceeded`, ou mentionnée par le modèle) : « Recherche incomplète » au lieu de « Introuvable ».
- **Pour 100 g et par portion, distincts** (révision du 10 déc. 2026) : chaque item donne `glucides_100g`, `glucides_portion`, `portion_libelle`, `portion_g`, quand la source les publie, et des `extraits` cités. Le modèle ne calcule jamais l'un depuis l'autre ; seule exception, source qui publie les glucides pour 100 g et le poids exact de la portion : il le signale (`portion_calculee`) et **le calcul est refait dans le code**, jamais repris du modèle, puis affiché « calculé ». L'ancien format (`glucides_g` + `portion`) se lit encore, comme une valeur par portion.
- **Contrôle de recopie** : chaque nombre gardé (pour 100 g, par portion, poids) doit figurer dans un extrait cité (« 42,5 », « 42.5 », « 42 g », à 0,05 près). Un nombre absent est écarté seul ; un item sans aucun nombre vérifié : « Recopie non vérifiable », sans chiffre.
- Coût réel (tokens, cache, recherches web à 10 $ / 1 000, tarifs du modèle) affiché en petit en bas des résultats, en build Debug seulement.
- Écran résultat : éléments avec deux lignes libellées, « Par portion · libellé (poids) » et « Pour 100 g » (« non publié » si absent), extrait et lien ; le **total sourcé se base sur les portions** (un élément qui n'a que sa valeur pour 100 g n'y est pas compté, et c'est dit) ; introuvables sans chiffre, nom puis raison en petit ; total sourcé, estimation de l'utilisateur, écart (affiché, jamais arbitré). « Utiliser ces valeurs » enregistre le total, la valeur pour 100 g et le poids (plat d'un seul élément), les URL, les extraits et la date ; « Garder mon estimation » ne change rien.

### Photos du produit

- Candidates par élément trouvé : les URL d'image rapportées par le modèle (4 au plus), plus l'image d'aperçu (`og:image`) de la page source, lue par l'app.
- Gardées seulement en `https` et si : même domaine enregistrable qu'une page consultée, ou hôte (CDN d'images) / adresse cités dans le texte d'une page lue. L'image d'aperçu déclarée par la page source est acceptée quel que soit son domaine. Adresses relatives résolues contre la page source. Dédoublonnées ; une image qui ne se charge pas est ignorée sans message.
- Un site qui refuse l'app (HTTP 403, cas de mcdonalds.fr pour un client non navigateur) n'est **pas** contourné : pas de faux User-Agent de navigateur. Il reste alors les images que le modèle a vues dans les pages lues côté Anthropic. Diagnostic en Debug : catégorie `ImagesProduit` dans la console.
- L'app contacte alors directement le site de l'enseigne (page source et images) ; aucune donnée de l'utilisateur n'est envoyée.
- Écran résultat : une vignette par élément s'il y a au moins une candidate, la première présélectionnée ; toucher ouvre une grille pour en choisir une autre ou « Aucune ». Aucune image trouvée : rien ne s'affiche.
- « Utiliser ces valeurs » ajoute les images choisies à la fiche, réduites comme les autres photos, marquées « Photo de l'enseigne » (`PhotoFiche.deLEnseigne`) et placées après les photos personnelles. Elles se retirent comme les autres.

## Page fiche

- Photos, enseigne, glucides déclarés et leur source (extraits, liens, date de consultation), plage des doses prises « Historique, pas une consigne », note.
- Courbes de toutes les prises alignées sur l'instant du repas, de 0 à 4 h : la dernière en bleu épais, les précédentes en gris, celles hors cible (verdict mauvais) en orange pointillé, plage cible en vert.
- Médianes (glycémie avant, pic, à 3 h) sur les prises retenues.
- Tableau : prise, avant, pic, +3 h, dose.
- **Prises polluées** : mêmes exclusions que « Repas à revoir » (`CalculExclusionsFenetre` : autre repas, insuline active, correction, resucrage, sport), plus repas exclu à la main ou pendant une période exclue. Elles restent dans le tableau, repérées par un cercle en pointillé et leur raison, très atténuées sur le graphique, et sortent des médianes et de la plage de doses.
- Courbes calculées **à la demande**, hors du thread principal, sans la limite des 45 jours (les mesures CGM sont persistées, seule la courbe dérivée ne l'est pas).
- Menu : Modifier, Archiver (sort de « Mes fiches », les prises restent), Supprimer (les repas restent dans le journal, leur `idFiche` est effacé).

## Depuis le détail d'un repas

- Repas pris depuis une fiche : « Voir la fiche ».
- Sinon : « Créer une fiche depuis ce repas » (titre = aliments, glucides = total, source « Somme des aliments saisis »). Le repas est rattaché, puis les repas passés de même composition (même signature que « Repas à revoir ») sont proposés au rattachement, tous cochés, rien sans « Rattacher ».
- Pas de nouvelle carte d'accueil.

## « Repas à revoir »

Un repas rattaché à une fiche se groupe **par sa fiche**, pas par sa composition : les prises d'un même plat sont réunies même si leurs noms ou leurs glucides diffèrent (la tolérance ±15 g ne s'applique pas aux fiches). Les repas sans fiche gardent le regroupement par signature.

## Limites connues (V1)

- Une seule fiche par repas (la première si plusieurs entrées de fiche).
- Le choix des fiches n'existe que dans la saisie et le détail d'un repas : pas de liste des fiches archivées.
- La recherche des valeurs publiées dépend d'une clé personnelle et de ce que l'enseigne publie ; un résultat vide est une réponse valide.
