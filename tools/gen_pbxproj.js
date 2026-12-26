'use strict';
// 生成 BinMTBBS.xcodeproj/project.pbxproj（纯 Node，无第三方依赖）
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const srcDir = path.join(root, 'BinMTBBS');
const projDir = path.join(root, 'BinMTBBS.xcodeproj');
const appName = 'BinMTBBS';

let counter = 0;
const nid = () => (++counter).toString(16).toUpperCase().padStart(24, '0');

function walk(dir, rel = '') {
  let result = [];
  for (const name of fs.readdirSync(dir).sort()) {
    if (name.startsWith('.')) continue;
    const full = path.join(dir, name);
    const r = rel ? rel + '/' + name : name;
    const st = fs.statSync(full);
    if (st.isDirectory()) {
      if (name.endsWith('.xcassets')) { result.push({ type: 'assets', rel: r, name }); continue; }
      result = result.concat(walk(full, r));
    } else if (name.endsWith('.swift')) {
      result.push({ type: 'swift', rel: r, name, dir: rel });
    }
  }
  return result;
}

const entries = walk(srcDir);
const swiftEntries = entries.filter(e => e.type === 'swift');
const assetsEntry = entries.find(e => e.type === 'assets');
if (!assetsEntry) throw new Error('Assets.xcassets not found');
const infoRel = 'Resources/Info.plist';
if (!fs.existsSync(path.join(srcDir, infoRel))) throw new Error('Info.plist not found');

const fileIds = new Map();
for (const e of swiftEntries) fileIds.set(e.rel, { ref: nid(), build: nid() });
const assetRef = nid(), assetBuild = nid(), plistRef = nid(), productRef = nid();
const projectId = nid(), targetId = nid();
const mainGroup = nid(), srcGroup = nid(), productsGroup = nid(), resourcesGroup = nid();
const phSources = nid(), phFrameworks = nid(), phResources = nid();
const cfgListProject = nid(), cfgListTarget = nid();
const cfgProjectDebug = nid(), cfgProjectRelease = nid(), cfgTargetDebug = nid(), cfgTargetRelease = nid();

// ---- groups ----
const groups = new Map(); // relDir -> {id, name, children: []}
function ensureGroup(relDir) {
  if (groups.has(relDir)) return groups.get(relDir);
  const parts = relDir ? relDir.split('/') : [];
  const id = nid();
  const g = { id, name: parts.length ? parts[parts.length - 1] : appName, path: parts.length ? parts[parts.length - 1] : appName, children: [] };
  groups.set(relDir, g);
  if (relDir) {
    const parentRel = parts.slice(0, -1).join('/');
    const parent = ensureGroup(parentRel);
    parent.children.push({ kind: 'group', id });
  }
  return g;
}
ensureGroup('');
for (const e of swiftEntries) {
  const g = ensureGroup(e.dir);
  g.children.push({ kind: 'file', id: fileIds.get(e.rel).ref, name: e.name });
}
// resources: assets at 'Resources' group, Info.plist referenced by Resources/Info.plist
const resGroup = ensureGroup('Resources');
resGroup.children.push({ kind: 'assets', id: assetRef, name: 'Assets.xcassets' });
resGroup.children.push({ kind: 'file', id: plistRef, name: 'Info.plist' });

// ---- PBXBuildFile ----
const buildFiles = [];
buildFiles.push(`\t\t${assetBuild} /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = ${assetRef} /* Assets.xcassets */; };`);
for (const e of swiftEntries) {
  const ids = fileIds.get(e.rel);
  buildFiles.push(`\t\t${ids.build} /* ${e.name} in Sources */ = {isa = PBXBuildFile; fileRef = ${ids.ref} /* ${e.name} */; };`);
}

// ---- PBXFileReference ----
const fileRefs = [];
fileRefs.push(`\t\t${productRef} /* ${appName}.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ${appName}.app; sourceTree = BUILT_PRODUCTS_DIR; };`);
fileRefs.push(`\t\t${assetRef} /* Assets.xcassets */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; };`);
fileRefs.push(`\t\t${plistRef} /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };`);
for (const e of swiftEntries) {
  const ids = fileIds.get(e.rel);
  fileRefs.push(`\t\t${ids.ref} /* ${e.name} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${e.name}; sourceTree = "<group>"; };`);
}

// ---- PBXGroup ----
const groupBlocks = [];
for (const [rel, g] of groups) {
  const children = [];
  // groups first, then files
  for (const c of g.children.filter(c => c.kind === 'group')) children.push(`\t\t\t\t${c.id} /* ${groups.get([rel, c.name].filter(Boolean).join('/')).name} */,`);
  for (const c of g.children.filter(c => c.kind === 'file')) children.push(`\t\t\t\t${c.id} /* ${c.name} */,`);
  for (const c of g.children.filter(c => c.kind === 'assets')) children.push(`\t\t\t\t${c.id} /* ${c.name} */,`);
  groupBlocks.push(`\t\t${g.id} /* ${g.name} */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
${children.join('\n')}
\t\t\t);
\t\t\tpath = ${g.path};
\t\t\tsourceTree = "<group>";
\t\t};`);
}
const rootGroupBlock = `\t\t${mainGroup} = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${srcGroup} /* ${appName} */,
\t\t\t\t${productsGroup} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${productsGroup} /* Products */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${productRef} /* ${appName}.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t};`;

// ---- Sources / Resources ----
const sourceBuilds = swiftEntries.map(e => `\t\t\t\t${fileIds.get(e.rel).build} /* ${e.name} in Sources */,`).join('\n');

const pbx = `// !$*UTF8*$!
{
\tarchiveVersion = 1;
\tclasses = {
\t};
\tobjectVersion = 56;
\tobjects = {

/* Begin PBXBuildFile section */
${buildFiles.join('\n')}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
${fileRefs.join('\n')}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t${phFrameworks} /* Frameworks */ = {
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
${rootGroupBlock}
${groupBlocks.join('\n')}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t${targetId} /* ${appName} */ = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = ${cfgListTarget} /* Build configuration list for PBXNativeTarget "${appName}" */;
\t\t\tbuildPhases = (
\t\t\t\t${phSources} /* Sources */,
\t\t\t\t${phFrameworks} /* Frameworks */,
\t\t\t\t${phResources} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = ${appName};
\t\t\tproductName = ${appName};
\t\t\tproductReference = ${productRef} /* ${appName}.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t${projectId} /* Project object */ = {
\t\t\tisa = PBXProject;
\t\t\tattributes = {
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {
\t\t\t\t\t${targetId} = {
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t};
\t\t\t\t};
\t\t\t};
\t\t\tbuildConfigurationList = ${cfgListProject} /* Build configuration list for PBXProject "${appName}" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t\t"zh-Hans",
\t\t\t);
\t\t\tmainGroup = ${mainGroup};
\t\t\tproductRefGroup = ${productsGroup} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t${targetId} /* ${appName} */,
\t\t\t);
\t\t};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t${phResources} /* Resources */ = {
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t${assetBuild} /* Assets.xcassets in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t${phSources} /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
${sourceBuilds}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
\t\t${cfgProjectDebug} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tMTL_FAST_MATH = YES;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_STRICT_CONCURRENCY = minimal;
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${cfgProjectRelease} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = NO;
\t\t\t\tMTL_FAST_MATH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t\tSWIFT_STRICT_CONCURRENCY = minimal;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\t${cfgTargetDebug} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tENABLE_PREVIEWS = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = BinMTBBS/Resources/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = cc.binmt.bbs;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = NO;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${cfgTargetRelease} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tENABLE_PREVIEWS = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = BinMTBBS/Resources/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = cc.binmt.bbs;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = NO;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t};
\t\t\tname = Release;
\t\t};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t${cfgListProject} /* Build configuration list for PBXProject "${appName}" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${cfgProjectDebug} /* Debug */,
\t\t\t\t${cfgProjectRelease} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
\t\t${cfgListTarget} /* Build configuration list for PBXNativeTarget "${appName}" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${cfgTargetDebug} /* Debug */,
\t\t\t\t${cfgTargetRelease} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
/* End XCConfigurationList section */
\t};
\trootObject = ${projectId} /* Project object */;
}
`;

fs.mkdirSync(projDir, { recursive: true });
fs.writeFileSync(path.join(projDir, 'project.pbxproj'), pbx);
console.log('Generated', path.relative(root, path.join(projDir, 'project.pbxproj')), 'with', swiftEntries.length, 'Swift files');
