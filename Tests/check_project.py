"""Structural release checks; does not claim to compile or run iOS code."""
from pathlib import Path
import json, plistlib, re, struct, xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
def require(condition,message):
    if not condition: raise AssertionError(message)
project=(ROOT/'SYNAPSE.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
definitions=set(re.findall(r'^([A-F0-9]{24}) =',project,re.M))
references=set(re.findall(r'(?<![A-F0-9])([A-F0-9]{24})(?![A-F0-9])',project))
require(not references-definitions, 'Undefined project references: '+str(references-definitions))
swift=list(ROOT.rglob('*.swift'))
for p in swift: require(p.relative_to(ROOT).as_posix() in project,'Missing Swift source: '+str(p))
for path in ['Synapse/Info.plist','SynapseWidgets/Info.plist','Synapse/Synapse.entitlements','SynapseWidgets/SynapseWidgets.entitlements']:
    with (ROOT/path).open('rb') as f: plistlib.load(f)
ET.parse(ROOT/'SYNAPSE.xcodeproj/xcshareddata/xcschemes/Synapse.xcscheme')
for contents in ROOT.rglob('Contents.json'):
    data=json.loads(contents.read_text())
    for image in data.get('images',[]):
        if image.get('filename'): require((contents.parent/image['filename']).stat().st_size>100,'Missing image '+image['filename'])
icon=ROOT/'Synapse/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png'
b=icon.read_bytes(); w,h,depth,color,*_=struct.unpack('>IIBBBBB',b[16:29])
require((w,h)==(1024,1024),'Icon must be 1024 square')
require(color==2,'App icon should be RGB without alpha channel')
for asset in ['Manrope.ttf','Manrope-LICENSE.txt','Orb.svg','SGOBridge.js','Background.html']:
    require((ROOT/'Synapse/Resources'/asset).stat().st_size>100,'Missing resource '+asset)
for p in swift:
    text=p.read_text(encoding='utf-8')
    require('figma.com/api/mcp/asset' not in text,'Temporary asset URL in code')
    require(not re.search(r'sk-[A-Za-z0-9]{20,}',text),'Possible embedded API key')
with (ROOT/'Synapse/Info.plist').open('rb') as f: info=plistlib.load(f)
require('app.synapse.personal.refresh' in info['BGTaskSchedulerPermittedIdentifiers'],'Missing background identifier')
tests=sum(len(re.findall(r'func test\w+\(',p.read_text(encoding='utf-8'))) for p in (ROOT/'SynapseTests').glob('*.swift'))
print(json.dumps({'project':'PASS','swiftFiles':len(swift),'projectObjects':len(definitions),'nativeTestsAuthored':tests,'nativeBuild':'NOT_RUN_REQUIRES_XCODE'},indent=2))
