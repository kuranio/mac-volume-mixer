<div align="center">
<img src="docs/icon.png" width="112" alt="">

# Mac Volume Mixer

**Un mando de volumen para cada aplicación, en la barra de menús del Mac.**

Baja el navegador sin tocar la música. Sin drivers de audio, sin cuenta y sin conexión a internet.

<a href="https://github.com/kuranio/mac-volume-mixer/releases/latest/download/Mac-Volume-Mixer.dmg"><img src="docs/download-button-es.svg" width="233" alt="Descargar para Mac"></a>

[Instalar](#instalar) · [Cómo funciona](#cómo-funciona) · [Licencia](#licencia) · [English](README.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/panel-es-dark.png">
  <img src="docs/panel-es-light.png" width="330" alt="Panel de Mac Volume Mixer: volumen general, salidas de sonido y un mando por aplicación">
</picture>
</div>

macOS tiene un solo volumen para todo. Mac Volume Mixer le da uno a cada aplicación y añade el volumen general y la elección de salida, así que puede ocupar el sitio del menú de sonido del sistema.

## Qué hace

- **Volumen por aplicación**, de 0 a 100 %, con botón de silencio. Con doble clic, el mando vuelve al 100 %.
- **Volumen general y salida de sonido** en el mismo panel.
- **Recuerda** el volumen de cada aplicación.
- **Agrupa los procesos auxiliares:** un navegador sale una vez, no cinco.
- **Un icono conocido:** cascos si los llevas puestos; si no, un altavoz con más o menos ondas.
- **Claro y oscuro**, con teclado y VoiceOver, en español y en inglés.

## Instalar

Necesitas macOS 15 o posterior, con chip de Apple o Intel.

1. **[Descarga Mac Volume Mixer](https://github.com/kuranio/mac-volume-mixer/releases/latest/download/Mac-Volume-Mixer.dmg)** y abre el archivo.
2. Arrastra la app a **Aplicaciones**.
3. Ábrela. La primera vez macOS la bloqueará, porque no está certificada por Apple (hace falta una cuenta de desarrollo de pago). Ve a **Ajustes del Sistema > Privacidad y seguridad**, baja y pulsa **Abrir igualmente**. Solo se hace una vez.
4. Haz clic en su icono de la barra de menús y elige **Dar permiso**, para que pueda usar el audio del sistema.

### Compilarla tú

Si prefieres no abrir una descarga que macOS no puede verificar, compílala desde el código. Necesitas Xcode 16 o posterior:

```bash
git clone https://github.com/kuranio/mac-volume-mixer.git
cd mac-volume-mixer
./build.sh install
```

### Sustituir el icono de sonido de macOS

1. En Ajustes del Sistema, abre el apartado de la barra de menús y el Centro de control, y deja de mostrar **Sonido** en la barra.
2. Con <kbd>⌘</kbd> pulsada, arrastra el icono de Mac Volume Mixer a donde quieras.
3. Marca **Abrir al iniciar sesión** en el panel.

### Desinstalar

Desmarca **Abrir al iniciar sesión**, sal de Mac Volume Mixer y muévela a la papelera. No deja ningún driver.

## Cómo funciona

Al 100 %, la aplicación suena directamente y Mac Volume Mixer no interviene. Por debajo, usa un [*process tap*](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) de Core Audio para silenciar su salida directa y reproducirla con el volumen elegido en el mismo dispositivo. Solo lo hace mientras la aplicación suena. Si Mac Volume Mixer se cierra, todas vuelven a su volumen normal.

## Privacidad

Mac Volume Mixer no se conecta a la red, no mide el uso y no tiene dependencias. El sonido pasa por la memoria y nunca se guarda. Solo pide el permiso **Solo grabación de audio del sistema**, que macOS exige a cualquier app que toque el sonido de otra.

## Conviene saber

- Los altavoces AirPlay solo salen en la lista cuando ya están conectados. Conéctalos desde el Centro de control o **Ajustes de sonido…**
- El volumen llega al 100 %; no amplifica.
- Está probada en un Mac con chip de Apple y macOS 26; en Intel, todavía no. Si algo falla en el tuyo, [abre una incidencia](https://github.com/kuranio/mac-volume-mixer/issues) con tu Mac, la versión de macOS y la salida de sonido.
- Consulta el permiso de audio con una función privada de macOS, así que no podría estar en la App Store tal como está.

## Licencia

[PolyForm Noncommercial 1.0.0](LICENSE.md). Puedes usar, modificar y compartir Mac Volume Mixer gratis para cualquier fin no comercial. **No se puede vender ni usar con fines comerciales.** Si la compartes, conserva la licencia y el [aviso](NOTICE).

Copyright 2026 Raúl García Díaz.
