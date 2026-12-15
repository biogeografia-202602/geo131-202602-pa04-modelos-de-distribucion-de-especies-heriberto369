library(terra)
library(dplyr)
library(readr)
library(maxnet)
library(rpart)
library(randomForest)
library(pROC)

dir.create("resultados/mapas", recursive = TRUE, showWarnings = FALSE)
set.seed(123)

# 1. CARGAR DATOS DEPURADOS
env <- rast("datos/rasters/variables_anolis_1km.tif")
occ <- read_csv("datos/ocurrencias_anolis_thin_1km.csv", show_col_types = FALSE)

# 2. GENERAR PUNTOS DE FONDO (pseudo-ausencias balanceadas para comparar los 3 modelos)
# Usamos el mismo número de puntos de fondo que de presencias (2112) para evitar desbalance en RF y CART
bg_pts <- spatSample(env, size = nrow(occ), method = "random", na.rm = TRUE, xy = TRUE, as.df = TRUE) %>%
  select(lon = x, lat = y) %>%
  mutate(pa = 0)

pres_pts <- occ %>%
  select(lon, lat) %>%
  mutate(pa = 1)

# Unir presencias y fondo, y extraer valores ambientales
datos_sp <- bind_rows(pres_pts, bg_pts)
vals_env <- terra::extract(env, datos_sp[, c("lon", "lat")], ID = FALSE)

  datos_mod <- bind_cols(datos_sp, vals_env) %>%
  na.omit() %>%
  mutate(pa_fac = factor(pa, levels = c(0, 1))) %>%
  as.data.frame()

# 3. VALIDACIÓN CRUZADA ESPACIAL (5 bloques geográficos con k-means)
bloques <- kmeans(datos_mod[, c("lon", "lat")], centers = 5, nstart = 25)$cluster
datos_mod$bloque <- bloques

# Función auxiliar para calcular AUC y TSS
calc_metricas <- function(obs, pred, bloque, modelo) {
  roc_obj <- roc(obs, pred, quiet = TRUE)
  auc_val <- as.numeric(auc(roc_obj))
  coords_opt <- coords(roc_obj, "best", ret = c("sensitivity", "specificity"), best.method = "youden")
  tss_val <- as.numeric(coords_opt$sensitivity[1] + coords_opt$specificity[1] - 1)
  tibble(bloque = bloque, modelo = modelo, AUC = auc_val, TSS = tss_val)
}

vars <- names(env)
resultados_cv <- list()

for (k in 1:5) {
  train <- datos_mod %>% filter(bloque != k)
  test  <- datos_mod %>% filter(bloque == k)
  
  # A) MaxEnt (maxnet)
  m_maxent <- maxnet(p = train$pa, data = train[, vars])
  p_maxent <- as.numeric(predict(m_maxent, test[, vars], type = "cloglog"))
  
  # B) CART (rpart)
  m_cart <- rpart(pa_fac ~ bio01_temp + bio12_prec + bio15_prec_est + pendiente,
                  data = train, method = "class")
  p_cart <- as.numeric(predict(m_cart, test[, vars], type = "prob")[, "1"])
  
  # C) Random Forest
  m_rf <- randomForest(pa_fac ~ bio01_temp + bio12_prec + bio15_prec_est + pendiente,
                       data = train, ntree = 500)
  p_rf <- as.numeric(predict(m_rf, test[, vars], type = "prob")[, "1"])
  
  # Guardar métricas del bloque k
  resultados_cv[[k]] <- bind_rows(
    calc_metricas(test$pa, p_maxent, k, "MaxEnt"),
    calc_metricas(test$pa, p_cart,   k, "CART"),
    calc_metricas(test$pa, p_rf,     k, "Random Forest")
  )
}

df_cv <- bind_rows(resultados_cv)

# Resumen de métricas (media y desviación estándar entre los 5 bloques)
resumen_metricas <- df_cv %>%
  group_by(modelo) %>%
  summarise(
    AUC_media = round(mean(AUC), 3),
    AUC_sd    = round(sd(AUC), 3),
    TSS_media = round(mean(TSS), 3),
    TSS_sd    = round(sd(TSS), 3)
  ) %>%
  arrange(desc(AUC_media))

print("--- MÉTRICAS DE VALIDACIÓN CRUZADA ESPACIAL (5 BLOQUES) ---")
print(resumen_metricas)
write_csv(resumen_metricas, "resultados/metricas_cv_espacial.csv")

# 4. AJUSTAR MODELOS FINALES CON TODOS LOS DATOS Y GENERAR MAPAS DE IDONEIDAD
mod_maxent_fin <- maxnet(p = datos_mod$pa, data = datos_mod[, vars])
mod_cart_fin   <- rpart(pa_fac ~ bio01_temp + bio12_prec + bio15_prec_est + pendiente,
                        data = datos_mod, method = "class")
mod_rf_fin     <- randomForest(pa_fac ~ bio01_temp + bio12_prec + bio15_prec_est + pendiente,
                               data = datos_mod, ntree = 500, importance = TRUE)

# Predecir sobre el raster de La Española
mapa_maxent <- predict(env, mod_maxent_fin, fun = function(m, d) as.numeric(predict(m, d, type = "cloglog")), na.rm = TRUE)
mapa_cart   <- predict(env, mod_cart_fin,   fun = function(m, d) as.numeric(predict(m, d, type = "prob")[, "1"]), na.rm = TRUE)
mapa_rf     <- predict(env, mod_rf_fin,     fun = function(m, d) as.numeric(predict(m, d, type = "prob")[, "1"]), na.rm = TRUE)

# Guardar rasters de idoneidad
writeRaster(mapa_maxent, "resultados/mapas/idoneidad_maxent.tif", overwrite = TRUE)
writeRaster(mapa_cart,   "resultados/mapas/idoneidad_cart.tif",   overwrite = TRUE)
writeRaster(mapa_rf,     "resultados/mapas/idoneidad_rf.tif",     overwrite = TRUE)

# Importancia de variables (Random Forest)
cat("\n--- IMPORTANCIA DE VARIABLES (Random Forest - MeanDecreaseGini) ---\n")
print(round(importance(mod_rf_fin)[, "MeanDecreaseGini", drop = FALSE], 2))