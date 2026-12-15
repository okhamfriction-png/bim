/// Hors du web : rien à nettoyer.
void clearUrlFragment() {}

/// Hors du web : pas de page à recharger.
void reloadPage() {}

/// Hors du web : le presse-papiers ne refuse jamais, pas de seconde méthode.
bool copyFallback(String text) => false;
