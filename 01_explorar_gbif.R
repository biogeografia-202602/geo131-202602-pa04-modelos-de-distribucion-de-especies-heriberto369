library(rgbif)
library(dplyr)
library(readr)

# 1. Obtener el taxonKey oficial del género Anolis en GBIF
anolis_key <- name_backbone(name = "Anolis", rank = "genus")$usageKey

# 2. Verificar cuántos registros existen en República Dominicana (DO) y Haití (HT)
n_do <- occ_count(taxonKey = anolis_key, country = "DO", hasCoordinate = TRUE, hasGeospatialIssue = FALSE)
n_ht <- occ_count(taxonKey = anolis_key, country = "HT", hasCoordinate = TRUE, hasGeospatialIssue = FALSE)

cat("Registros en RD:", n_do, "\n")
cat("Registros en Haití:", n_ht, "\n")
cat("Total en La Española:", n_do + n_ht, "\n")

# 3. Descarga exploratoria (ajusta limit si quieres traer más; máximo 100,000 en occ_data)
res_gbif <- occ_data(
  taxonKey = anolis_key,
  country = c("DO", "HT"),
  hasCoordinate = TRUE,
  hasGeospatialIssue = FALSE,
  limit = 10000
)

# Unir resultados de ambos países
datos_anolis <- bind_rows(res_gbif$DO$data, res_gbif$HT$data)

# 4. Ver qué especies tienen más registros (útil para decidir género vs. especie)
resumen_especies <- datos_anolis %>%
  filter(!is.na(species)) %>%
  count(species, sort = TRUE)

print(head(resumen_especies, 15))

# 5. Depuración básica y guardado (< 50 MB para GitHub)
ocurrencias_limpias <- datos_anolis %>%
  select(species, decimalLongitude, decimalLatitude, year, countryCode, basisOfRecord, coordinateUncertaintyInMeters) %>%
  rename(lon = decimalLongitude, lat = decimalLatitude) %>%
  filter(!is.na(lon), !is.na(lat)) %>%
  distinct(species, lon, lat, .keep_all = TRUE)

dir.create("datos", showWarnings = FALSE)
write_csv(ocurrencias_limpias, "datos/ocurrencias_anolis_espaniola.csv")