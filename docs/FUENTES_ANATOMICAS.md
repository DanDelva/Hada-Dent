# Fuentes anatómicas gratuitas y modelos 3D abiertos

Esta guía reúne los libros y repositorios gratuitos en los que se apoya el **Atlas 3D** de HaDa Dent.
También indica de dónde puedes descargar modelos reales para abrirlos en la app desde
**Aprender → Atlas 3D → Tus modelos 3D → Importar** (formatos `.stl`, `.obj`, `.glb` y `.gltf`).

> **Licencias:** revisa siempre la licencia en la página de cada recurso antes de usarlo; las de
> abajo son las publicadas en esas páginas al momento de escribir esta guía. Para uso personal de
> estudio, todas estas licencias lo permiten. Ningún modelo de terceros viene incluido en la app:
> cada usuario los descarga y los importa en su dispositivo, donde quedan **solo locales** (no se
> sincronizan).

## Cómo se construyen los modelos de la app

Los dientes del Atlas 3D son **modelos paramétricos** generados en el dispositivo (sin descargas ni
servicios externos), a partir de:

| Dato | Fuente |
|---|---|
| Longitud de corona y raíz; diámetros mesiodistal y vestíbulo-lingual de corona y cuello | Tabla de medidas de *Wheeler's Dental Anatomy, Physiology and Occlusion* (Nelson, 11.ª ed., 2020) |
| Número de raíces y configuración de conductos más frecuente | Vertucci FJ. *Oral Surg Oral Med Oral Pathol.* 1984;58(5):589-599 |
| Disposición de cúspides, rebordes marginales, cámara pulpar y cuernos pulpares | Wheeler; *Human Teeth: Key Skills and Clinical Illustrations* (IntechOpen, 2020) |
| Espesor de esmalte (más grueso en cúspides que en fosas) | Suwa G, Kono RT. *Anthropological Science.* 2005;113(3):273-289 (acceso abierto en J-STAGE) |
| Inserción supracrestal y nivel de la cresta ósea | Gargiulo AW, et al. *J Periodontol.* 1961;32:261-267 |
| Color de los tejidos (esmalte, dentina, pulpa, cemento, hueso, encía) | Berkovitz, *Oral Anatomy, Histology and Embryology*; *Histology and Embryology for Dental Hygiene* (OER) |

El estilo visual es **realista**. Cada tejido tiene su propio material:

- **Esmalte:** translúcido y brillante. En el cuello es más cálido porque la dentina se transparenta; en el borde incisal se ve azulado y en las fisuras tiene pigmentación.
- **Dentina:** veteada.
- **Pulpa:** vascularizada.
- **Hueso:** trabecular, con cortical en la cresta.
- **Encía:** marginal, adherida con punteado y mucosa alveolar más roja.
- **Metales:** pulidos.

Son modelos **esquemáticos** construidos con promedios: la anatomía real varía.

## Libros y textos gratuitos (acceso abierto)

| Recurso | Qué aporta | Licencia |
|---|---|---|
| **Human Teeth: Key Skills and Clinical Illustrations** (Akarslan Z, Bourzgui F, eds.; IntechOpen, 2020; DOI 10.5772/intechopen.81278) | Nomenclatura, sistemas de numeración, morfología de cada pieza, morfología de conductos y formas de implantes | CC BY 3.0 |
| **Tooth Morphology Overview** (capítulo de IntechOpen, 2019) | Morfología de corona y raíz, nomenclatura | CC BY 3.0 |
| **Histology and Embryology for Dental Hygiene** (Open Oregon Educational Resources) | Histología de esmalte, dentina, pulpa, cemento, ligamento y encía | Licencia abierta (OER) |
| **Oral Facial Anatomy Open Modular Textbook** (Confederation College, eCampusOntario) | Anatomía bucofacial y morfología dentaria para cursos | CC BY-NC-ND (solo lectura) |
| **Suwa y Kono 2005**, *Anthropological Science* (J-STAGE) | Medición de espesor de esmalte en molares con micro-CT | Acceso abierto |

Enlaces:

- [Human Teeth (catálogo DOAB)](https://oalib-perpustakaan.upi.edu/Record/doab_20_500_12854_67207/Description)
- [Histology and Embryology for Dental Hygiene](https://open.umn.edu/opentextbooks/textbooks/histology-and-embryology-for-dental-hygiene)
- [Suwa y Kono 2005](https://www.jstage.jst.go.jp/article/ase/113/3/113_3_273/_article)

## Repositorios de modelos 3D

| Repositorio | Modelos útiles | Licencia | Formato |
|---|---|---|---|
| **NIH 3D** (Institutos Nacionales de Salud de EE. UU.) | *Upper dental tooth model* (3DPX-003002) y su par inferior: arcadas reales con base | Dominio público | STL, GLB |
| **NIH 3D** | Terceros molares impactados a partir de tomografía de haz cónico (3DPX-000281) | Dominio público | STL |
| **NIH 3D** | Mandíbula con dientes segmentada desde TC (3DPX-000902) | CC BY-NC (uso no comercial) | STL |
| **Z-Anatomy** (atlas anatómico 3D libre, basado en BodyParts3D) | Cuerpo humano completo para Blender; exporta la región que necesites | CC BY-SA 4.0 | Blender → exporta a OBJ/GLB |
| **Open 3D Model** (anatomytool.org) | Cráneo y esqueleto con etiquetas | CC BY-SA | Archivos fuente para descargar |
| **Sketchfab** (filtro «Downloadable» + licencia CC) | Hay modelos dentales con licencia CC BY; revisa cada uno | Según el modelo | GLB / glTF / OBJ |
| **Teeth3DS+** (escaneos intraorales anonimizados, MICCAI) | 1800 escaneos de 900 pacientes con dientes segmentados | Términos propios («Other»): léelos y regístrate antes de usarlos | OBJ |

Enlaces:

- NIH 3D: [3DPX-003002](https://3d.nih.gov/entries/3DPX-003002), [3DPX-000281](https://3d.nih.gov/entries/3DPX-000281) y [3DPX-000902](https://3d.nih.gov/entries/3DPX-000902)
- [Z-Anatomy](https://github.com/LluisV/Z-Anatomy)
- [Open 3D Model](https://anatomytool.org/node/63904)
- [Sketchfab](https://sketchfab.com/3d-models/human-teeth-c4c569f0e08948e2a572007a7a5726f2) (ejemplo de modelo con licencia CC BY)
- [Teeth3DS+ (artículo y enlace a los datos)](https://arxiv.org/abs/2210.06094)

Los capítulos de IntechOpen y el libro de Oral Facial Anatomy se encuentran buscando su título en
IntechOpen y en eCampusOntario Open Library.

Evita los sitios de pago (TurboSquid, CGTrader) y los modelos que prohíben redistribuir o que piden
tarjeta: no hacen falta.

## Cómo importar un modelo en la app

1. Descarga el modelo en tu computadora o teléfono. Prefiere **STL** o **GLB** (un solo archivo).
   - Si es `.gltf` con archivos aparte (`.bin` y texturas), descarga la versión `.glb`.
   - Si está comprimido con Draco, vuelve a exportarlo sin compresión (por ejemplo, en Blender: *Exportar → glTF → sin compresión*).
2. En HaDa Dent abre **Aprender → Atlas 3D → Tus modelos 3D → Importar** y elige el archivo (máx. 60 MB).
3. La app une vértices repetidos y, si el modelo es muy pesado, lo simplifica a unos 30 000 triángulos
   para que gire con fluidez en el teléfono. Los modelos glTF se giran para que «arriba» coincida.
4. En el visor puedes girar, acercar, cambiar la transparencia y hacer cortes en los tres ejes.

Si el modelo es de un paciente (escaneo intraoral o tomografía), usa solo archivos **anonimizados y con
consentimiento**; quedan guardados únicamente en tu dispositivo.
