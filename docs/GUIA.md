# Guía: probar Demoledores en Roblox Studio

El código del juego está en archivos dentro de este repositorio. Para verlo en
Roblox Studio usamos **Rojo**, un programa que copia los archivos a Studio y
los mantiene sincronizados: si cambias un archivo, Studio se actualiza solo.

Solo tienes que hacer los pasos 1 a 4 **una vez**. Después, cada vez que
quieras probar el juego, ve directo al paso 5.

Las instrucciones son para **Windows**. Si usas Mac, mira las notas 🍎.

---

## 1. Descarga el proyecto a tu ordenador

1. Instala **GitHub Desktop**: https://desktop.github.com y entra con tu cuenta de GitHub.
2. En GitHub Desktop: **File → Clone repository**, elige `neopochdiaz-art/Demoledores`
   y pulsa **Clone**. Apunta la carpeta donde lo guarda (por ejemplo
   `Documentos\GitHub\Demoledores`).
3. Arriba, en **Current branch**, elige la rama `main`.
   (Si todavía no has aceptado el cambio en GitHub, elige la rama
   `claude/project-thread-n0drji` para probarlo antes.)

## 2. Instala Rokit (el instalador de herramientas)

1. Abre el menú Inicio, escribe **PowerShell** y ábrelo.
2. Copia y pega esta línea y pulsa Enter:

   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```

3. Cuando termine, **cierra PowerShell** y ábrelo otra vez (si no, no encontrará Rokit).

🍎 En Mac, abre la app **Terminal** y pega:
`curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`

## 3. Instala Rojo

1. Abre una terminal **dentro de la carpeta del proyecto**. La forma fácil:
   en GitHub Desktop, menú **Repository → Open in Command Prompt**
   (o en el Explorador de archivos, entra en la carpeta, escribe `powershell`
   en la barra de direcciones y pulsa Enter).
2. Escribe:

   ```
   rokit install
   ```

   Si te pregunta si confías en la herramienta, responde que sí (`y`).
3. Comprueba que funciona:

   ```
   rojo --version
   ```

   Debe decir `Rojo 7.7.1`.

## 4. Instala el plugin de Rojo en Roblox Studio

1. **Cierra Roblox Studio** si lo tienes abierto.
2. En la misma terminal escribe:

   ```
   rojo plugin install
   ```

3. Abre Roblox Studio. En la pestaña **Plugins** (o en la barra de plugins)
   tiene que aparecer un botón **Rojo**.

## 5. Conecta el proyecto con Studio (cada vez que quieras trabajar)

1. En la terminal, dentro de la carpeta del proyecto, escribe:

   ```
   rojo serve
   ```

   Déjala abierta. Pondrá algo como `Rojo server listening on port 34872`.
2. En Roblox Studio crea un sitio nuevo con la plantilla **Baseplate**.
3. Pulsa el botón **Rojo** de los plugins y luego **Connect**.
4. Si te pregunta, acepta. En el Explorer verás aparecer:
   - `ReplicatedStorage → Shared` y `Remotes`
   - `ServerScriptService → Server`
   - `StarterPlayer → StarterPlayerScripts → Client`

## 6. ¡Juega!

1. Pulsa **Play** (o F5).
2. Delante de ti hay un edificio. Arriba verás la barra de demolición.
3. Pulsa **1** para coger el **Mazo** y haz clic en el edificio (en móvil, toca).
4. Cuando la barra llegue al 100%, cobras el contrato y aparece otro edificio.
5. Con 300 $ abre la **🛒 Tienda** (botón a la derecha) y compra el
   **Mazo de acero**. Pulsa **2** para usarlo.

Para probar con varios jugadores: pestaña **Test → Clients and Servers**,
elige 2 jugadores y pulsa **Start**.

## 7. Activa el guardado del dinero (opcional para probar)

El dinero solo se guarda si el juego está publicado y tiene permiso:

1. **File → Publish to Roblox** y dale un nombre (por ejemplo "Demoledores").
2. **Home → Game Settings → Security** y activa
   **Enable Studio Access to API Services**. Pulsa **Save**.
3. Juega, gana dinero, para el juego y vuelve a pulsar Play: el dinero sigue ahí.

Si no haces esto, el juego funciona igual, pero en la ventana **Output**
verás un aviso de que no se guarda. Es normal.

## 8. Cambiar cosas del juego

Con `rojo serve` funcionando, abre `src/shared/Config.lua` con cualquier
editor (te recomendamos **Visual Studio Code**), cambia un número, guarda el
archivo y vuelve a pulsar Play en Studio. Ejemplos:

- `reward = 60` → cuánto paga un edificio.
- `price = 300` → precio del Mazo de acero.
- `CompletePercent = 0.8` → qué parte hay que destruir para cobrar.

⚠️ Haz los cambios de código en los archivos, **no** dentro de Studio:
Rojo copia de los archivos a Studio, y lo que edites en Studio se perderá.

---

## Problemas frecuentes

| Problema | Solución |
|---|---|
| `rokit` o `rojo` "no se reconoce como comando" | Cierra y vuelve a abrir la terminal. Si sigue, reinicia el ordenador. |
| El botón Rojo no sale en Studio | Cierra Studio, ejecuta `rojo plugin install` otra vez y vuelve a abrirlo. |
| El plugin no conecta | Comprueba que `rojo serve` sigue abierto en la terminal y que estás en la carpeta del proyecto. |
| No veo el edificio | Mira la ventana **View → Output** por si hay errores en rojo y mándamelos. |
| Va lento | Baja `MaxParts` o `DebrisLifetime` en `Config.lua`. |
