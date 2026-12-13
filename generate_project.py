"""Generate a dependency-free Xcode project. Run with Python 3 on Windows or macOS.

project.yml is also supplied for teams that prefer XcodeGen; use either generator.
"""
from pathlib import Path
import hashlib
import json
import plistlib
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
objects = {}
def ident(name): return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def q(value): return json.dumps(str(value), ensure_ascii=False)
def add(key, isa, values):
    value = ident(key)
    objects[value] = {'isa': isa, **values}
    return value
def raw(value): return ('RAW', value)
def render(value):
    if isinstance(value, tuple): return value[1]
    if isinstance(value, list): return '(' + ', '.join(render(x) for x in value) + ')'
    if isinstance(value, dict): return '{' + ' '.join(q(k) + ' = ' + render(v) + ';' for k,v in value.items()) + '}'
    return q(value)
def ref(key): return raw(ident(key))

app_info = {
 'CFBundleDevelopmentRegion': 'ru', 'CFBundleDisplayName':'SYNAPSE',
 'CFBundleExecutable':'$(EXECUTABLE_NAME)', 'CFBundleIdentifier':'$(PRODUCT_BUNDLE_IDENTIFIER)',
 'CFBundleInfoDictionaryVersion':'6.0', 'CFBundleName':'$(PRODUCT_NAME)', 'CFBundlePackageType':'APPL',
 'CFBundleShortVersionString':'0.4.0', 'CFBundleVersion':'5', 'LSRequiresIPhoneOS':True,
 'UILaunchScreen':{}, 'CADisableMinimumFrameDurationOnPhone':True, 'UIAppFonts':['Manrope.ttf','Jost_400Regular.ttf','Jost_700Bold.ttf'],
 'NSFaceIDUsageDescription':'Разблокировка SYNAPSE на этом iPhone.',
 'NSCameraUsageDescription':'Фото заданий и страниц учебника для добавления в SYNAPSE.',
 'NSPhotoLibraryUsageDescription':'Добавление фотографий заданий и учебников.',
 'NSCalendarsFullAccessUsageDescription':'Планирование учебы и личного времени в выбранном календаре.',
 'BGTaskSchedulerPermittedIdentifiers':['app.synapse.personal.refresh'], 'UIBackgroundModes':['fetch'],
 'NSSupportsLiveActivities':True,
 'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':False},
 'CFBundleURLTypes':[{'CFBundleURLSchemes':['synapse']}],
 'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait'],
}
extension_info = {k:v for k,v in app_info.items() if k.startswith('CFBundle')}
extension_info.update({'CFBundlePackageType':'XPC!', 'CFBundleDisplayName':'SYNAPSE Widgets', 'NSExtension':{'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'}})
for filename,info in [('Synapse/Info.plist',app_info),('SynapseWidgets/Info.plist',extension_info)]:
    with (ROOT/filename).open('wb') as f: plistlib.dump(info,f,sort_keys=False)

all_files = sorted(p for p in (ROOT/'Synapse').rglob('*') if p.is_file() and '.xcassets' not in str(p) and p.suffix not in ['.png'])
all_files += sorted((ROOT/'SynapseWidgets').glob('*.swift')) + sorted((ROOT/'SynapseTests').glob('*.swift'))
all_files += [ROOT/'Synapse/Resources/Assets.xcassets']
file_refs = {}
for p in all_files:
    relative = p.relative_to(ROOT).as_posix()
    types = {'.swift':'sourcecode.swift','.metal':'sourcecode.metal','.plist':'text.plist.xml','.entitlements':'text.plist.entitlements','.js':'sourcecode.javascript','.svg':'text.xml','.ttf':'file','.txt':'text'}
    file_refs[relative] = add('file:'+relative,'PBXFileReference',{'path':relative,'sourceTree':'SOURCE_ROOT','lastKnownFileType':'folder.assetcatalog' if p.suffix=='.xcassets' else types.get(p.suffix,'text')})
products = []
for name,ext,typ in [('Synapse','app','wrapper.application'),('SynapseWidgets','appex','wrapper.app-extension'),('SynapseTests','xctest','wrapper.cfbundle')]:
    products.append(raw(add('product:'+name,'PBXFileReference',{'explicitFileType':typ,'path':name+'.'+ext,'sourceTree':'BUILT_PRODUCTS_DIR','includeInIndex':'0'})))
add('products','PBXGroup',{'children':products,'name':'Products','sourceTree':'<group>'})
add('main','PBXGroup',{'children':[raw(x) for x in file_refs.values()]+[ref('products')],'sourceTree':'<group>'})
shared=['Synapse/Core/LiveLesson.swift','Synapse/Core/Models.swift','Synapse/Core/WidgetBridge.swift']
target_ids=[]
for name,prefix,product_type in [('Synapse','Synapse/','com.apple.product-type.application'),('SynapseWidgets','SynapseWidgets/','com.apple.product-type.app-extension'),('SynapseTests','SynapseTests/','com.apple.product-type.bundle.unit-test')]:
    sources=[r for r in file_refs if r.endswith(('.swift','.metal')) and (r.startswith(prefix) or name=='SynapseWidgets' and r in shared)]
    resources=[r for r in file_refs if name=='Synapse' and r.startswith('Synapse/Resources/')]
    source_build=[raw(add('build:'+name+':'+r,'PBXBuildFile',{'fileRef':raw(file_refs[r])})) for r in sources]
    resource_build=[raw(add('build:'+name+':'+r,'PBXBuildFile',{'fileRef':raw(file_refs[r])})) for r in resources]
    add('sources:'+name,'PBXSourcesBuildPhase',{'buildActionMask':'2147483647','files':source_build,'runOnlyForDeploymentPostprocessing':'0'})
    add('resources:'+name,'PBXResourcesBuildPhase',{'buildActionMask':'2147483647','files':resource_build,'runOnlyForDeploymentPostprocessing':'0'})
    add('frameworks:'+name,'PBXFrameworksBuildPhase',{'buildActionMask':'2147483647','files':[],'runOnlyForDeploymentPostprocessing':'0'})
    phases=[ref('sources:'+name),ref('frameworks:'+name),ref('resources:'+name)]
    dependencies=[]
    depends='SynapseWidgets' if name=='Synapse' else 'Synapse' if name=='SynapseTests' else None
    if depends:
        proxy=add('proxy:'+name,'PBXContainerItemProxy',{'containerPortal':ref('project'),'proxyType':'1','remoteGlobalIDString':ref('target:'+depends),'remoteInfo':depends})
        dependencies=[raw(add('dependency:'+name,'PBXTargetDependency',{'target':ref('target:'+depends),'targetProxy':raw(proxy)}))]
    if name=='Synapse':
        embed=add('embed-widget','PBXBuildFile',{'fileRef':ref('product:SynapseWidgets'),'settings':{'ATTRIBUTES':['RemoveHeadersOnCopy']}})
        add('embed','PBXCopyFilesBuildPhase',{'buildActionMask':'2147483647','dstPath':'','dstSubfolderSpec':'13','files':[raw(embed)],'name':'Embed App Extensions','runOnlyForDeploymentPostprocessing':'0'})
        phases.append(ref('embed'))
    configurations=[]
    for mode in ['Debug','Release']:
        settings={'PRODUCT_NAME':name,'PRODUCT_BUNDLE_IDENTIFIER':'app.synapse.personal'+('' if name=='Synapse' else '.widgets' if name=='SynapseWidgets' else '.tests'),
                  'SWIFT_VERSION':'5.0','IPHONEOS_DEPLOYMENT_TARGET':'17.0','TARGETED_DEVICE_FAMILY':'1','SDKROOT':'iphoneos',
                  'SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','CODE_SIGN_STYLE':'Automatic',
                  'SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG' if mode=='Debug' else '',
                  'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode=='Debug' else '-O',
                  'LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@executable_path/../../Frameworks'],
                  'GENERATE_INFOPLIST_FILE':'NO' if name!='SynapseTests' else 'YES',
                  'ENABLE_TESTABILITY':'YES' if mode=='Debug' else 'NO'}
        if name!='SynapseTests':
            settings['INFOPLIST_FILE']=prefix+'Info.plist'; settings['CODE_SIGN_ENTITLEMENTS']=prefix+name+'.entitlements'
        if name=='Synapse':
            settings['ASSETCATALOG_COMPILER_APPICON_NAME']='AppIcon';settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation']='YES'
        if name=='SynapseWidgets': settings.update({'SKIP_INSTALL':'YES','APPLICATION_EXTENSION_API_ONLY':'YES'})
        if name=='SynapseTests': settings.update({'TEST_HOST':'$(BUILT_PRODUCTS_DIR)/Synapse.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Synapse','BUNDLE_LOADER':'$(TEST_HOST)'})
        configurations.append(raw(add('config:'+name+':'+mode,'XCBuildConfiguration',{'buildSettings':settings,'name':mode})))
    add('configs:'+name,'XCConfigurationList',{'buildConfigurations':configurations,'defaultConfigurationIsVisible':'0','defaultConfigurationName':'Release'})
    target_ids.append(raw(add('target:'+name,'PBXNativeTarget',{'buildConfigurationList':ref('configs:'+name),'buildPhases':phases,'buildRules':[],'dependencies':dependencies,'name':name,'productName':name,'productReference':ref('product:'+name),'productType':product_type})))
project_configs=[]
for mode in ['Debug','Release']:
    project_configs.append(raw(add('config:project:'+mode,'XCBuildConfiguration',{'buildSettings':{'CLANG_ENABLE_MODULES':'YES','SWIFT_VERSION':'5.0','IPHONEOS_DEPLOYMENT_TARGET':'17.0','SWIFT_STRICT_CONCURRENCY':'minimal'},'name':mode})))
add('configs:project','XCConfigurationList',{'buildConfigurations':project_configs,'defaultConfigurationIsVisible':'0','defaultConfigurationName':'Release'})
add('project','PBXProject',{'attributes':{'LastUpgradeCheck':'1600','BuildIndependentTargetsInParallel':'YES'},'buildConfigurationList':ref('configs:project'),'compatibilityVersion':'Xcode 14.0','developmentRegion':'ru','hasScannedForEncodings':'0','knownRegions':['ru','en','Base'],'mainGroup':ref('main'),'productRefGroup':ref('products'),'projectDirPath':'','projectRoot':'','targets':target_ids})
project=ROOT/'SYNAPSE.xcodeproj';project.mkdir(exist_ok=True)
contents='// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'
contents+='\n'.join(k+' = '+render(v)+';' for k,v in objects.items())
contents+='\n}; rootObject = '+ident('project')+'; }\n'
(project/'project.pbxproj').write_text(contents,encoding='utf-8')
scheme=ET.Element('Scheme',LastUpgradeVersion='1600',version='1.3')
def buildable(parent,name): ET.SubElement(parent,'BuildableReference',BuildableIdentifier='primary',BlueprintIdentifier=ident('target:'+name),BuildableName=name+('.app' if name=='Synapse' else '.xctest'),BlueprintName=name,ReferencedContainer='container:SYNAPSE.xcodeproj')
build=ET.SubElement(scheme,'BuildAction',parallelizeBuildables='YES',buildImplicitDependencies='YES'); entries=ET.SubElement(build,'BuildActionEntries')
entry=ET.SubElement(entries,'BuildActionEntry',buildForTesting='YES',buildForRunning='YES',buildForProfiling='YES',buildForArchiving='YES',buildForAnalyzing='YES');buildable(entry,'Synapse')
test=ET.SubElement(scheme,'TestAction',buildConfiguration='Debug',selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB',selectedLauncherIdentifier='Xcode.IDEFoundation.Launcher.LLDB',shouldUseLaunchSchemeArgsEnv='YES'); tests=ET.SubElement(test,'Testables');testref=ET.SubElement(tests,'TestableReference',skipped='NO');buildable(testref,'SynapseTests')
launch=ET.SubElement(scheme,'LaunchAction',buildConfiguration='Debug',selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB',selectedLauncherIdentifier='Xcode.IDEFoundation.Launcher.LLDB',launchStyle='0',useCustomWorkingDirectory='NO',ignoresPersistentStateOnLaunch='NO',debugDocumentVersioning='YES',debugServiceExtension='internal',allowLocationSimulation='YES');runnable=ET.SubElement(launch,'BuildableProductRunnable',runnableDebuggingMode='0');buildable(runnable,'Synapse')
ET.SubElement(scheme,'AnalyzeAction',buildConfiguration='Debug');ET.SubElement(scheme,'ArchiveAction',buildConfiguration='Release',revealArchiveInOrganizer='YES')
schemes=project/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
ET.indent(scheme);ET.ElementTree(scheme).write(schemes/'Synapse.xcscheme',encoding='utf-8',xml_declaration=True)
print(f'Generated {project.name}: {len(sources)} test sources, {len(file_refs)} file references, 3 targets')
