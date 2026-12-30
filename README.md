# Demoledores

Juego de Roblox: hasta 8 amigos aceptan contratos de demolición, rompen
edificios pieza a pieza con física real, ganan dinero y compran herramientas
más fuertes.

👉 **¿Primera vez? Lee la [guía para probar el juego](docs/GUIA.md).**

## Qué hay en el juego

- **Parcelas**: hasta 8 jugadores por servidor, cada uno con su propia obra
  (nadie más puede tocarla, y solo oyes los golpes de la parcela donde estás).
  Botones para ir a tu obra o a la tienda.

- **10 contratos** cada vez más duros: Caseta, Casa, Bloque de pisos, Torre, Hotel,
  Rascacielos de acero, Torre de cristal, Fortaleza, Megatorre y Palacio dorado.
  Cada uno desbloquea el siguiente.
- **Rangos**: de Aprendiz a **Dios de la demolición** (el objetivo final).
- **Clasificación global** en un panel gigante junto al punto de aparición.
- **Tienda física**: un edificio con escaparate y el mostrador de Paco, donde se abre
  el **catálogo** con fotos 3D de todos los mazos.
- **40 mazos**: 30 normales (de madera a infinito) y 10 **de rebirth** que no se
  pierden nunca. Cada uno con su forma, colores, brillos y estelas.
- **Rebirth**: tras demoler el Palacio dorado, vuelves a empezar ganando +50 % de
  dinero para siempre y desbloqueas los mazos de rebirth.
- **Estadísticas**: Fuerza (más daño; se entrena con la pesa y rompiendo),
  Resistencia (más stamina) y Velocidad (corres más), que suben esprintando.
- **Correr con stamina**: Shift en el ordenador o el botón 🏃 en el móvil.
- **Regalo diario** con racha de 7 días y **códigos** (DEMOLEDORES, MAZAZO...).
- **Misiones diarias**: 3 cada día, se cobran solas al cumplirlas.
- **Logros**: 16 premios que se cobran una vez (bloques, edificios, dinero, mazos,
  obreros, Fuerza y rebirths).
- **Hora dorada**: cada 15 minutos, 2 minutos de dinero x2 en todos los servidores.
- **Obreros**: se contratan con Rosa en la tienda (5 niveles, hasta 3 a la vez),
  te siguen y pican tu obra solos. No se pierden con el rebirth.
- **Estilos de rebirth**: con 1 rebirth los edificios son de neón, con 2 de hielo,
  con 3 de lava y con 4 de oro (luego se repite), con estrellas en el cartel.
- **Cofre de obra**: en 1 de cada 4 edificios hay un cofre brillante en la planta
  baja. Se abre con 3 golpes o una explosión y da dinero o explosivos.
- **Auto-golpe** (nivel 5 o primer rebirth): botón AUTO o tecla Q, al mismo ritmo que a mano.
- **Bonus de amigos**: +10 % de dinero por cada amigo de Roblox en tu servidor (máx. +30 %).
- **Números de daño** al golpear, música suave y ajustes de volumen y modo ligero.
- **Puestos de Robux**: el VIP y los packs de dinero, al fondo de la tienda; la suerte y las mascotas, al lado de Lola.
- **Dinamita** y **bola de demolición** por unidades (máx. 10 de cada); su precio sube con tu edificio y sirven igual en los edificios altos.
- **Bloque dorado** y **TNT** en cada edificio; **combos** con multiplicador.
- **Física**: bloques que se parten, cristales que estallan, derrumbes en cascada.
- **Interiores** con escaleras, habitaciones y muebles.
- **Cinemáticas**: presentación de cada contrato nuevo y cámara alrededor del derrumbe.
- **Ciudad viva**: carretera con coches y autobuses, avatares de verdad por las aceras, obreros que hablan,
  playa con muelle y faro, barcos, globos, pájaros, dirigible y una grúa que se mueve.
- Efectos, sonidos, temblor de cámara y ambiente de atardecer.
- Se guarda todo con DataStore (dinero, mazos, explosivos, nivel, récords).

## Estructura

```
default.project.json   Le dice a Rojo dónde va cada carpeta dentro de Roblox
rokit.toml             Versión de Rojo que usa el proyecto
src/
  shared/Config.lua    TODOS los números del juego (precios, daño, recompensas...)
  shared/ (solo cliente) Ui.lua (piezas y PAPELES DE COLOR de la interfaz), Particulas.lua,
                         Rotulos.lua y Cine.lua (las usa Effects.client.lua)
  server/              Scripts del servidor (ServerScriptService)
    Main.server.lua      Arranca todo y prepara a cada jugador
    DataService.lua      Guardar y cargar datos
    BuildingService.lua  Edificios: romper, pagar y limpiar
    Construccion.lua     Levanta cada edificio y su parcela
    Derrumbe.lua         Qué bloques se quedan sin apoyo y cómo desaparecen los escombros
    Estilos.lua          Aspecto de cada contrato, estilos de rebirth y edificios raros
    Furniture.lua        Muebles del interior
    ToolService.lua      Mazos, explosivos, golpes y compras
    ShopService.lua      La tienda física
    LeaderboardService.lua  Panel de clasificación global
    WorldService.lua     El paisaje fijo: suelo, playa, carretera, ciudad, plaza, grúa
    StatService.lua      Correr con stamina y rebirth
    RewardService.lua    Regalo diario y códigos
    QuestService.lua     Misiones diarias
    AchievementService.lua  Logros
    EventService.lua     Hora dorada (dinero x2)
    WorkerService.lua    Obreros: contratar, buscar bloque y golpear
    FriendService.lua    Bonus de dinero por jugar con amigos
    PassService.lua      Pases de juego (apagados hasta poner sus números en Config)
    Adornos.lua          Molduras y detalles de los edificios
  client/              Scripts del jugador (StarterPlayerScripts)
    ToolController.client.lua  Golpear al hacer clic o tocar
    Hud.client.lua             Dinero, barra de progreso, avisos y tienda
    Effects.client.lua         Partículas, sonidos, temblor, combos y celebración
    World.client.lua           Lo que se mueve en el paisaje (coches, gente, barcos...)
    Vida.client.lua            Lo que reacciona a ti (árboles, arbustos, palomas...) y la META
    Shop.client.lua            Catálogo de mazos de la tienda
    Progress.client.lua        Stamina, estadísticas, rebirth, regalo y códigos
    Quests.client.lua          Ventana de misiones
    Achievements.client.lua    Ventana de logros
    Workers.client.lua         Avatares de los obreros y ventana para contratarlos
    Sound.client.lua           Música y clics de los botones
    Welcome.client.lua         Bienvenida para jugadores nuevos
```

## Color: a dónde va el ojo

- **Dorado que se mueve = "ve aquí ahora"**, y solo una cosa a la vez (la META y su botón).
- Interfaz (`Ui.Role`): verde = hazlo, azul = información, rojo = cerrar o borrar, apagado = aún no.
- Ciudad: los edificios pierden color cuanto más lejos están (`CITY_FADE` en WorldService).
- Golpes: chispas blancas; las doradas son para críticos, bloque dorado y cofres.

¿Quieres cambiar algo del juego, como el precio de un mazo o la recompensa de un
edificio? Empieza por `src/shared/Config.lua`. Para añadir un código nuevo, copia
una línea de `Config.Codes`.

## Cosas que están solo en el sitio (no en el código)

Algunas cosas no se pueden crear con código y están guardadas en el archivo del
juego en Roblox Studio. Si empiezas un sitio nuevo, hay que volver a ponerlas:

- **`ReplicatedStorage.Modelos`**: carpeta con los modelos 3D. Sin ella el
  servidor se queda esperando y el juego no arranca. Edificios: Edificio1-4,
  Oficinas, RascacielosCristal y RascacielosPiedra. Naturaleza: Arbol1, Arbol2,
  Arbusto y Palmera. Otros: Fuente, Excavadora y Banco. Vehículos (un Model con un
  MeshPart "cuerpo" y 4 "rueda", apoyado en el suelo): Coche, Todoterreno, Taxi,
  Policia, Deportivo, Pickup, Autobus y Camion. Están subidos a tu cuenta de Roblox:
  no los borres. Todos miran hacia -Z.
- **`ReplicatedStorage.Personas`**: 16 avatares R15 hechos con personajes gratuitos
  de Roblox, más Obrero1-3 con casco y chaleco. Sin esta carpeta no hay gente por
  la ciudad.
- **Lighting**: LightingStyle = Realistic y PrioritizeLightingQuality activado.
- **Terrain**: GrassLength = 0.1 y Decoration activado.
- **Jugadores por servidor**: al publicar, pon Max Players = 8 en la
  configuración del juego (una parcela por jugador).
