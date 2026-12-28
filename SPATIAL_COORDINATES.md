# Coordinate
Metri, sistema destrorso, Y verso l'alto, origine della prima stanza acquisita. Ogni stanza nasce con un'origine propria: `collocazione` la riporta a quella comune. Matrici 4x4 per colonne, da locale a proprietà.
Superfici: X larghezza, Y altezza, Z normale. In pianta si usa XZ. Con almeno due bandierine distanti, `Georeferenza` calcola rotazione e spostamento fra pianta e WGS84 (est = X, nord = -Z a rotazione nulla), senza cambiare la scala. Contano solo le bandierine legate a stanze di posizione certa. La quota assoluta non è presente.
Nord: `gradi` è il giro in senso orario che porta il nord in alto. Cambia solo il disegno; le coordinate salvate non girano.
