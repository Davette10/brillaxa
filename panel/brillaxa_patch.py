#!/usr/bin/env python3
# Brillaxa patcher. Makes a patched COPY of the Brilliant UI binary (switch-ui) whose home screen
# gets a "Home Assistant" button and loads /etc/ha-panel/HaView.qml. Never modifies the input file.
#
# The original home screen QML is read from YOUR panel's own binary; only Brillaxa's additions are
# inserted here. No Brilliant code is shipped with Brillaxa.
#
# Usage: brillaxa_patch.py <switch-ui in> <switch-ui out>
# Exit 0 = patched copy written. Non-zero = do not use the output (the launcher then runs stock).
import sys, re, struct, zlib, hashlib, os

# sha256 of the home screen QML this patch was written for (Brilliant firmware v26.12.02.1)
KNOWN_HOME_SHA = "653f4aec671ffbb0675756c150bd8b9c45696a03ad3e7efdaff11a8d6bc69c37"

BUTTON = '''            Rectangle {
                id: haButton
                width: 200; height: 32; radius: 16
                color: Styles.theme.level1Color
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: homeScreen.overflowMenuHeight + 4
                Text {
                    anchors.centerIn: parent
                    text: "Home Assistant"
                    color: "white"
                    font.pixelSize: Styles.fontSizeSmall
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: haLoader.wanted = true
                }
            }
'''
LOADER = '''        Loader {
            id: haLoader
            property bool wanted: true
            anchors.fill: parent
            z: 1000
            active: wanted
            visible: wanted && homeScreen.inMenuMode
            source: "file:///etc/ha-panel/HaView.qml"
            onLoaded: item.backRequested.connect(function() { haLoader.wanted = false })
        }
'''

def build_qml(orig):
    lines = []
    for l in orig.split('\n'):
        if l.strip().startswith('//'):
            continue                                   # drop comment lines: the result must fit the original slot
        if '//' in l and '"' not in l:
            l = re.sub(r'\s+//.*$', '', l)             # drop trailing comments
        lines.append(l)
    q = '\n'.join(lines)
    anchor = '            Component {\n                id: shortcutComponent\n'
    if q.count(anchor) != 1: sys.exit("button anchor not found")
    q = q.replace(anchor, BUTTON + anchor)
    end = q.rindex('    }\n}')
    return q[:end] + LOADER + q[end:]

src, dst = sys.argv[1:3]
b = bytearray(open(src, 'rb').read())
hits = []
for m in re.finditer(rb'\x78[\x9c\xda\x01\x5e]', b):
    s = m.start()
    if s < 8: continue
    ln, ul = struct.unpack('>II', b[s-8:s])
    if not (8 < ln < 400000 and 0 < ul < 2000000): continue
    try: d = zlib.decompress(bytes(b[s:s+ln-4]))
    except Exception: continue
    if len(d) == ul and b'id: homeScreen' in d and b'showPictureFrame' in d:
        hits.append((s, ln, d))
if len(hits) != 1: sys.exit("expected 1 home screen entry, found %d" % len(hits))
s, ln, d = hits[0]
if hashlib.sha256(d).hexdigest() != KNOWN_HOME_SHA:
    sys.exit("home screen QML differs from the known version (different firmware?); not patching")
q = build_qml(d.decode()).encode()
c = zlib.compress(q, 9)
if len(c) + 4 > ln: sys.exit("patched QML too big: %d > %d" % (len(c) + 4, ln))
b[s-8:s] = struct.pack('>II', len(c) + 4, len(q))
b[s:s+len(c)] = c
# The UI ships Qt Quick Compiler units ("qv4cdata") that Qt prefers over QML source.
# Invalidate the home screen's unit so Qt falls back to the patched source for that screen only.
keys = [k.encode('utf-16-le') for k in ('showPictureFrame', 'overflowMenuHeight', 'contentClickPropagater')]
offs = [bytes(b).find(k) for k in keys]
if any(o < 0 for o in offs) or any(bytes(b).count(k) != 1 for k in keys): sys.exit("compiled home screen unit not found")
mags = {bytes(b).rfind(b'qv4cdata', 0, o) for o in offs}
if len(mags) != 1 or -1 in mags: sys.exit("home screen identifiers span several compiled units")
m = mags.pop()
b[m:m+8] = b'qv4cdatX'
open(dst, 'wb').write(b); os.chmod(dst, 0o700)
print("patched ok: slot %d bytes, used %d" % (ln, len(c) + 4))
