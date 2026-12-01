# SPDX-FileCopyrightText: 2017 Nextcloud GmbH and Nextcloud contributors
# SPDX-FileCopyrightText: 2012 ownCloud GmbH
# SPDX-License-Identifier: GPL-2.0-or-later
#
# keep the application name and short name the same or different for dev and prod build
# or some migration logic will behave differently for each build
if(NEXTCLOUD_DEV)
    set( APPLICATION_NAME       "HeyCloudDev" )
    set( APPLICATION_SHORTNAME  "HeyCloudDev" )
    set( APPLICATION_EXECUTABLE "heyclouddev" )
    set( APPLICATION_ICON_NAME  "HeyCloud" )
else()
    set( APPLICATION_NAME       "HeyCloud" )
    set( APPLICATION_SHORTNAME  "HeyCloud" )
    set( APPLICATION_EXECUTABLE "heycloud" )
    set( APPLICATION_ICON_NAME  "${APPLICATION_SHORTNAME}" )
endif()

set( APPLICATION_CONFIG_NAME "${APPLICATION_EXECUTABLE}" )
set( APPLICATION_DOMAIN     "heyvalue.com" )
set( APPLICATION_VENDOR     "HeyValue" )
set( APPLICATION_UPDATE_URL "https://updates.heyvaluex.com/cloud/" CACHE STRING "URL for updater (staging; releases: package.ps1 -Release -UpdateUrl https://updates.heyvalue.com/cloud/)" )
set( APPLICATION_HELP_URL   "https://help.heyvalue.com/cloud/" CACHE STRING "URL for the help menu" )

# Legacy product that HeyCloud replaces (decision D1): the upstream "unbranded -> branded" account migration
# imports %APPDATA%\<APPLICATION_LEGACY_NAME>\<APPLICATION_LEGACY_CONFIG_NAME>.cfg (accounts, folders, keychain
# entries stored under the legacy app name) instead of the official Nextcloud client's configuration.
set( APPLICATION_LEGACY_NAME        "HeyValueCloud" )
set( APPLICATION_LEGACY_CONFIG_NAME "heyvaluecloud" )
if(APPLE)
    # macOS bundle ID and pkg identifier of HeyValueCloud 3.4.2: the HeyCloud pkg quits and removes it
    # (admin/osx/pre_install.sh), container-migration.plist moves ~/Library/Preferences/HeyValueCloud into HeyCloud's
    # sandbox container, and the account migration above imports it from there.
    set( APPLICATION_LEGACY_REV_DOMAIN "com.heyvaluecloud.desktopclient" )
endif()

# HeyCloud releases carry a plain version ("35.0.3", no "daily"). NEXTCLOUD.cmake is read before VERSION.cmake.
if(NOT DEFINED MIRALL_VERSION_SUFFIX)
    set( MIRALL_VERSION_SUFFIX "" )
endif()

# Default macOS builds (Nextcloud + NextcloudDev) use the Icon Composer (.icon)
# format for the app icon. That format can only be compiled by a recent enough
# toolchain (Xcode 26 ships the actool that understands .icon, and macOS 26
# provides the matching SDK), so we gate the modern pipeline on the build
# environment. Older environments — and branded customer builds, which use a
# different APPLICATION_NAME and ship their own colourful icon SVG — fall back
# to the historical Inkscape + ECM (ecm_add_app_icon) .icns pipeline instead.
#
# The Xcode/actool version is the real capability gate; the macOS check is a
# coarse secondary guard. Detection runs every configure and is intentionally
# NOT cached, so the decision self-heals once the build host is upgraded without
# requiring a clean reconfigure. Pass -DMACOS_USE_ICON_COMPOSER=ON/OFF to
# override auto-detection entirely.
if(APPLE)
    execute_process(COMMAND sw_vers -productVersion
        OUTPUT_VARIABLE _macos_product_version RESULT_VARIABLE _macos_ver_result
        OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    execute_process(COMMAND xcodebuild -version
        OUTPUT_VARIABLE _xcodebuild_version_raw RESULT_VARIABLE _xcode_ver_result
        OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)

    set(MACOS_ICON_COMPOSER_TOOLCHAIN_SUPPORTED OFF)
    if(_macos_ver_result EQUAL 0 AND _xcode_ver_result EQUAL 0)
        string(REGEX MATCH "Xcode ([0-9]+\\.[0-9]+)" _ "${_xcodebuild_version_raw}")
        set(_xcode_version "${CMAKE_MATCH_1}")
        message(STATUS "Detected build environment: macOS ${_macos_product_version}, Xcode ${_xcode_version}")
        if(_macos_product_version VERSION_GREATER_EQUAL "26.5"
           AND _xcode_version VERSION_GREATER_EQUAL "26.5")
            set(MACOS_ICON_COMPOSER_TOOLCHAIN_SUPPORTED ON)
        endif()
    endif()

    if(NOT DEFINED MACOS_USE_ICON_COMPOSER)
        # HeyCloud: theme/colored/AppIcon.icon is the HeyCloud icon (#FE6540 fill + branding/logo-white.svg),
        # used for HeyCloud and HeyCloudDev alike.
        if(EXISTS "${CMAKE_SOURCE_DIR}/theme/colored/AppIcon.icon/icon.json"
           AND MACOS_ICON_COMPOSER_TOOLCHAIN_SUPPORTED)
            set(MACOS_USE_ICON_COMPOSER ON)
            message(STATUS "Using Icon Composer (.icon) format for the macOS app icon.")
        else()
            set(MACOS_USE_ICON_COMPOSER OFF)
        endif()
    endif()

    if(NOT MACOS_USE_ICON_COMPOSER)
        message(STATUS "macOS app icon: using legacy ECM .icns pipeline.")
        # Restore the macOS-specific (squircle) icon for the default builds so the
        # legacy pipeline emits Nextcloud-macOS.icns rather than the generic logo.
        # Branded builds keep their own ${APPLICATION_ICON_NAME}-icon.svg.
        # HeyCloud: never fall back to the Nextcloud macOS icon (the dev build too uses HeyCloud-icon.svg).
        if(APPLICATION_NAME STREQUAL "Nextcloud"
           AND EXISTS "${CMAKE_SOURCE_DIR}/theme/colored/Nextcloud-macOS-icon.svg")
            set(APPLICATION_ICON_NAME "Nextcloud-macOS")
            message(STATUS "Using macOS-specific application icon: ${APPLICATION_ICON_NAME}")
        endif()
    endif()
endif()

set( APPLICATION_ICON_SET   "SVG" )
set( APPLICATION_SERVER_URL "https://cloud.heyvalue.com" CACHE STRING "URL for the server to use. If entered, the UI field will be pre-filled with it" )
set( APPLICATION_SERVER_URL_ENFORCE ON ) # If set and APPLICATION_SERVER_URL is defined, the server can only connect to the pre-defined URL

# Setup wizard: no Sign up / Self-host buttons (they point to nextcloud.com / docs.nextcloud.com).
# These are option()s declared later in CMakeLists.txt; with CMP0077 (CMake >= 3.13) the normal variable wins.
set( WIZARD_HIDE_SIGNUP_BUTTON ON )
set( WIZARD_HIDE_SELF_HOST_BUTTON ON )
set( APPLICATION_REV_DOMAIN "com.heyvalue.cloud.desktopclient" )
set( APPLICATION_REV_DOMAIN_DBUS "desktopclient.cloud.heyvalue.com" )
if(APPLE)
    # Konibit Technologies SRL (HeyValue). Prefix of the app group and of the FinderSync broker bundle ID.
    set( DEVELOPMENT_TEAM "55XVMNHV6T" CACHE STRING "Apple Development Team ID" )
    # Sparkle EdDSA public key (base64, 32 bytes) of HeyCloud's own key pair, generated by Mircea on 2026-12-01.
    # The private key stays in Mircea's login keychain (generate_keys --account heycloud) + offline backup;
    # it never enters the repo. Updates signed with any other key (e.g. Nextcloud's) are rejected.
    set( SPARKLE_PUBLIC_ED_KEY "6A/mVDxnRqAc2zxyrKJLv/vvvInBis1FM+qG7D5JqFo=" CACHE STRING "Sparkle EdDSA public key (SUPublicEDKey)" )
else()
    set( DEVELOPMENT_TEAM "" CACHE STRING "Apple Development Team ID" )
endif()
set( APPLICATION_VIRTUALFILE_SUFFIX "heycloud" CACHE STRING "Virtual file suffix (not including the .)")
set( APPLICATION_OCSP_STAPLING_ENABLED OFF )
set( APPLICATION_FORBID_BAD_SSL OFF )

set( LINUX_PACKAGE_SHORTNAME "heycloud" )
# Linux application ID = rev domain (decided 2026-11-29, no legacy Linux users): .desktop file, hicolor icon name,
# systemd user unit and QGuiApplication::desktopFileName are all "com.heyvalue.cloud.desktopclient".
set( LINUX_APPLICATION_ID "${APPLICATION_REV_DOMAIN}")
if(LINUX)
    set( APPLICATION_ICON_NAME "${LINUX_APPLICATION_ID}" )
    # HeyValueCloud never shipped on Linux: no account import at all on Linux, neither from the official
    # Nextcloud client nor from ownCloud 2.x (Windows keeps the HeyValueCloud migration, decision D1).
    set( DISABLE_ACCOUNT_MIGRATION ON )
endif()

set( THEME_CLASS            "NextcloudTheme" )
set( WIN_SETUP_BITMAP_PATH  "${CMAKE_SOURCE_DIR}/admin/win/nsi" )

set( MAC_INSTALLER_BACKGROUND_FILE "${CMAKE_SOURCE_DIR}/admin/osx/installer-background.png" CACHE STRING "The MacOSX installer background image")

# set( THEME_INCLUDE          "${OEM_THEME_DIR}/mytheme.h" )
# set( APPLICATION_LICENSE    "${OEM_THEME_DIR}/license.txt )

## Updater options
option( BUILD_UPDATER "Build updater" ON )

option( WITH_PROVIDERS "Build with providers list" ON )

option( ENFORCE_VIRTUAL_FILES_SYNC_FOLDER "Enforce use of virtual files sync folder when available" OFF )
option( DISABLE_VIRTUAL_FILES_SYNC_FOLDER "Disable use of virtual files sync folder even when available" OFF )

option(ENFORCE_SINGLE_ACCOUNT "Enforce use of a single account in desktop client" OFF)

option( DO_NOT_USE_PROXY "Do not use system wide proxy, instead always do a direct connection to server" OFF )

option( WIN_DISABLE_USERNAME_PREFILL "Do not prefill the Windows user name when creating a new account" OFF )

## Theming options
set(NEXTCLOUD_BACKGROUND_COLOR "#FE6540" CACHE STRING "Default HeyCloud background color")
set( APPLICATION_WIZARD_HEADER_BACKGROUND_COLOR ${NEXTCLOUD_BACKGROUND_COLOR} CACHE STRING "Hex color of the wizard header background")
set( APPLICATION_WIZARD_HEADER_TITLE_COLOR "#ffffff" CACHE STRING "Hex color of the text in the wizard header")
option( APPLICATION_WIZARD_USE_CUSTOM_LOGO "Use the logo from ':/client/theme/colored/wizard_logo.(png|svg)' else the default application icon is used" ON )

#
## Windows Shell Extensions & MSI - IMPORTANT: Generate new GUIDs for custom builds with "guidgen" or "uuidgen"
#
if(WIN32)
    # HeyCloud GUIDs — generated once on 2026-11-26, identical in heyvalue/35.0, 4.0 and 3.17 (see BRANDING.md §5.1)

    # Context Menu
    set( WIN_SHELLEXT_CONTEXT_MENU_GUID      "{A05BC674-4E70-4347-B819-E2CA21F22AD1}" )

    # Overlays
    set( WIN_SHELLEXT_OVERLAY_GUID_ERROR     "{D36CB9EC-8E8E-47BE-AAE8-A80347DBC69C}" )
    set( WIN_SHELLEXT_OVERLAY_GUID_OK        "{D99541A8-3415-48D8-8CD6-C9518954D468}" )
    set( WIN_SHELLEXT_OVERLAY_GUID_OK_SHARED "{9BABAAAF-ED3F-4B49-8313-326415AC90C7}" )
    set( WIN_SHELLEXT_OVERLAY_GUID_SYNC      "{6BC860F3-C395-4970-B751-8A5F6F2A6EDA}" )
    set( WIN_SHELLEXT_OVERLAY_GUID_WARNING   "{5B04ED11-4D06-4B88-BA27-EB237B54355B}" )

    # MSI Upgrade Code (without brackets) — the legacy HeyValueCloud 3.4.2 UpgradeCode (decision D1 = upgrade path):
    # installing HeyCloud replaces an installed HeyValueCloud.
    set( WIN_MSI_UPGRADE_CODE                "428A71CC-B73A-49B6-AA18-4CE3B296E0EE" )

    # Windows build options
    option( BUILD_WIN_MSI "Build MSI scripts and helper DLL" OFF )
    option( BUILD_WIN_TOOLS "Build Win32 migration tools" OFF )
endif()

if (APPLE AND CMAKE_OSX_DEPLOYMENT_TARGET VERSION_GREATER_EQUAL 11.0)
    option( BUILD_FILE_PROVIDER_MODULE "Build the macOS virtual files File Provider module" OFF )
endif()
