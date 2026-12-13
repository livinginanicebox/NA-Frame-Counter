#include "audio/SoundPlayer.hpp"
#include "engine/ProbeController.hpp"
#include "ui/ModMenuPopup.hpp"

#include <Geode/Geode.hpp>
#include <Geode/loader/SettingV3.hpp>
#include <Geode/utils/Keyboard.hpp>

using namespace geode::prelude;

namespace {

void toggleModMenu() {
    if (auto* scene = cocos2d::CCDirector::sharedDirector()->getRunningScene()) {
        if (auto* existing = typeinfo_cast<na_frame_counter::ui::ModMenuPopup*>(
            scene->getChildByID("minlol12.na-frame-counter/mod-menu-popup")
        )) {
            existing->closePopup();
            return;
        }
    }
    na_frame_counter::ui::ModMenuPopup::openOrFocus();
}

} // namespace

$on_mod(Loaded) {
    using namespace na_frame_counter;

    engine::ProbeController::get().onSettingsChanged();

    // Geode v6 returns ListenerHandle* (already leaked for the lifetime of the
    // mod) and marks it [[nodiscard]], so the result has to be consumed.
    (void)listenForAllSettingChanges([](std::string_view, std::shared_ptr<SettingV3>) {
        engine::ProbeController::get().onSettingsChanged();
    });

    (void)ButtonSettingPressedEventV3(Mod::get(), "open-mod-menu").listen([](std::string_view) {
        ui::ModMenuPopup::openOrFocus();
    });

    (void)listenForKeybindSettingPresses("open-menu-keybind", [](Keybind const&, bool down, bool repeat, double) {
        if (!down || repeat) return;
        toggleModMenu();
    });

    // Preload the currently selected ding so the first measured window is instant
    audio::SoundPlayer::get().preload(engine::ProbeController::get().config());
}
