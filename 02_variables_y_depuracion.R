library(rnaturalearth)
library(elevatr)
library(terra)
library(sf)
library(dplyr)
library(readr)

dir.create("datos/rasters", recursive = TRUE, showWarnings = FALSE)

# 1. POLÍGONO DE LA ESPAÑOLA (local con rnaturalearth)
isla_sf <- ne_countries(
  country = c("Dominican Republic", "Haiti"),
  scale = "medium",
  returnclass = "sf"
) %>%
  st_union() %>%
  st_as_sf()

espanola <- vect(isla_sf)
writeVector(espanola, "datos/la_espanola.gpkg", overwrite = TRUE)

# 2. CLIMA (CHELSA v2.1 a ~1 km, lectura remota solo del recorte de La Española)
base_url <- "/vsicurl/https://os.zhdk.cloud.switch.ch/chelsav2/GLOBAL/climatologies/1981-2010/bio/"
urls <- paste0(base_url, c(
  "CHELSA_bio1_1981-2010_V.2.1.tif",   # Temperatura media anual
  "CHELSA_bio4_1981-2010_V.2.1.tif",   # Estacionalidad de la temperatura
  "CHELSA_bio12_1981-2010_V.2.1.tif",  # Precipitación anual
  "CHELSA_bio15_1981-2010_V.2.1.tif"   # Estacionalidad de la precipitación
))

# Leer y recortar directamente a la extensión de La Española
clima_esp <- rast(urls) %>%
  crop(espanola) %>%
  mask(espanola)

names(clima_esp) <- c("bio01_temp", "bio04_temp_est", "bio12_prec", "bio15_prec_est")

# 3. RELIEVE (AWS Terrain Tiles vía elevatr)
elev_raw <- get_elev_raster(locations = isla_sf, z = 7, clip = "bbox")
elev_esp <- rast(elev_raw) %>%
  resample(clima_esp) %>%
  mask(espanola)
names(elev_esp) <- "elevacion"

pend_esp <- terrain(elev_esp, v = "slope", unit = "degrees")
names(pend_esp) <- "pendiente"

# Unir todas las candidatas
env_stack <- c(clima_esp, elev_esp, pend_esp)

# 4. VERIFICAR COLINEALIDAD (Spearman)
set.seed(123)
muestra_env <- spatSample(env_stack, size = 5000, method = "random", na.rm = TRUE)
matriz_cor  <- round(cor(muestra_env, method = "spearman"), 2)
print("Matriz de correlación (Spearman):")
print(matriz_cor)

# 5. GUARDAR LAS 4 VARIABLES FINALES
env_final <- env_stack[[c("bio01_temp", "bio12_prec", "bio15_prec_est", "pendiente")]]
writeRaster(env_final, "datos/rasters/variables_anolis_1km.tif", overwrite = TRUE)

# 6. ADELGAZAMIENTO ESPACIAL (1 registro por celda de ~1 km)
occ <- read_csv("datos/ocurrencias_anolis_espaniola.csv", show_col_types = FALSE)

occ_vect <- vect(occ, geom = c("lon", "lat"), crs = "EPSG:4326")
occ_en_isla <- terra::intersect(occ_vect, espanola)

celdas <- cellFromXY(env_final[[1]], crds(occ_en_isla))
occ_thin <- as.data.frame(occ_en_isla, geom = "XY") %>%
  mutate(celda = celdas) %>%
  filter(!is.na(celda)) %>%
  distinct(celda, .keep_all = TRUE) %>%
  select(lon = x, lat = y, species, year, countryCode)

write_csv(occ_thin, "datos/ocurrencias_anolis_thin_1km.csv")

cat("\n--- RESUMEN ---\n")
cat("Registros originales en CSV:", nrow(occ), "\n")
cat("Registros tras adelgazamiento (1 km):", nrow(occ_thin), "\n")
cat("Peso del raster final (MB):", round(file.size("datos/rasters/variables_anolis_1km.tif") / 1e6, 2), "MB\n")