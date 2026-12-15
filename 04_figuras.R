library(terra)
library(sf)
library(rnaturalearth)
library(dplyr)
library(readr)
library(ggplot2)

dir.create("resultados/figuras", recursive = TRUE, showWarnings = FALSE)

# 1. CARGAR CAPAS BASE (con frontera RD - Haití)
paises_sf <- ne_countries(
  country = c("Dominican Republic", "Haiti"),
  scale = "medium",
  returnclass = "sf"
)

occ <- read_csv("datos/ocurrencias_anolis_thin_1km.csv", show_col_types = FALSE)

m_maxent <- rast("resultados/mapas/idoneidad_maxent.tif")
m_rf     <- rast("resultados/mapas/idoneidad_rf.tif")
m_cart   <- rast("resultados/mapas/idoneidad_cart.tif")

# ==============================================================================
# FIGURA 1: MAPA DE OCURRENCIAS DEPURADAS (ggplot2 + frontera + océano)
# ==============================================================================
p1 <- ggplot() +
  geom_sf(data = paises_sf, fill = "#f4f4f2", color = "#4a4a4a", linewidth = 0.4) +
  geom_point(data = occ, aes(x = lon, y = lat),
             color = "#1b6b3a", alpha = 0.65, size = 0.8) +
  coord_sf(xlim = c(-74.6, -68.2), ylim = c(17.4, 20.2), expand = FALSE) +
  labs(
    title = "Registros depurados del género Anolis en La Española",
    subtitle = "n = 2,112 presencias independientes tras adelgazamiento espacial (~1 km)",
    x = "Longitud", y = "Latitud"
  ) +
  theme_bw(base_size = 11) +
  theme(
    panel.background = element_rect(fill = "#e6f2f8"),
    panel.grid.major = element_line(color = "white", linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 13),
    plot.subtitle = element_text(color = "grey30", size = 10)
  )

ggsave("resultados/figuras/fig1_ocurrencias_anolis.png", p1,
       width = 8, height = 5, dpi = 300)

# ==============================================================================
# FIGURA 2: MAPAS DE IDONEIDAD APILADOS EN VERTICAL (grandes y nítidos)
# ==============================================================================
df_maxent <- as.data.frame(m_maxent, xy = TRUE, na.rm = TRUE) %>%
  rename(idoneidad = 3) %>% mutate(modelo = "MaxEnt (AUC = 0.580 | TSS = 0.158)")
df_rf <- as.data.frame(m_rf, xy = TRUE, na.rm = TRUE) %>%
  rename(idoneidad = 3) %>% mutate(modelo = "Random Forest (AUC = 0.566 | TSS = 0.130)")
df_cart <- as.data.frame(m_cart, xy = TRUE, na.rm = TRUE) %>%
  rename(idoneidad = 3) %>% mutate(modelo = "CART (AUC = 0.557 | TSS = 0.117)")

df_mapas <- bind_rows(df_maxent, df_rf, df_cart) %>%
  mutate(modelo = factor(modelo, levels = c(
    "MaxEnt (AUC = 0.580 | TSS = 0.158)",
    "Random Forest (AUC = 0.566 | TSS = 0.130)",
    "CART (AUC = 0.557 | TSS = 0.117)"
  )))

p2 <- ggplot() +
  geom_raster(data = df_mapas, aes(x = x, y = y, fill = idoneidad)) +
  geom_sf(data = paises_sf, fill = NA, color = "black", linewidth = 0.35) +
  facet_wrap(~ modelo, ncol = 1) +
  scale_fill_viridis_c(option = "viridis", limits = c(0, 1), name = "Idoneidad ambiental") +
  coord_sf(xlim = c(-74.6, -68.2), ylim = c(17.4, 20.2), expand = FALSE) +
  labs(
    title = "Idoneidad ambiental predicha para el género Anolis en La Española",
    x = "Longitud", y = "Latitud"
  ) +
  theme_bw(base_size = 11) +
  theme(
    panel.background = element_rect(fill = "#eef5f9"),
    strip.background = element_rect(fill = "#2c3e50"),
    strip.text = element_text(color = "white", face = "bold", size = 10.5),
    legend.position = "bottom",
    legend.key.width = unit(2, "cm"),
    plot.title = element_text(face = "bold", size = 13, hjust = 0.5)
  )

ggsave("resultados/figuras/fig2_mapas_idoneidad.png", p2,
       width = 7.5, height = 11.5, dpi = 300)

# ==============================================================================
# FIGURA 3: IMPORTANCIA DE VARIABLES (sin cortes y con etiquetas limpias)
# ==============================================================================
df_imp <- tibble(
  variable = c(
    "Precipitación anual (BIO12)",
    "Estacionalidad de precipitación (BIO15)",
    "Pendiente del terreno (grados)",
    "Temperatura media anual (BIO01)"
  ),
  importancia = c(577.66, 571.07, 498.10, 390.84)
) %>%
  mutate(variable = reorder(variable, importancia))

p3 <- ggplot(df_imp, aes(x = importancia, y = variable)) +
  geom_col(fill = "#2b6cb0", width = 0.65) +
  geom_text(aes(label = sprintf("%.1f", importancia)), hjust = -0.15, size = 3.8, fontface = "bold") +
  scale_x_continuous(limits = c(0, 680), expand = c(0, 0)) +
  labs(
    title = "Importancia relativa de las variables ambientales",
    subtitle = "Modelo Random Forest (índice MeanDecreaseGini)",
    x = "Importancia relativa (MeanDecreaseGini)",
    y = NULL
  ) +
  theme_minimal(base_size = 11) +
  theme(
    panel.grid.major.y = element_blank(),
    plot.title = element_text(face = "bold", size = 13),
    plot.subtitle = element_text(color = "grey30", size = 10),
    axis.text.y = element_text(size = 10.5, color = "black")
  )

ggsave("resultados/figuras/fig3_importancia_variables.png", p3,
       width = 8, height = 4.2, dpi = 300)

cat("Las 3 figuras mejoradas se guardaron correctamente en resultados/figuras/\n")