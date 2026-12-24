#pragma once

#include "Functions.h"

#include "IComponentInterface.h"
#include "ZEntity.h"
#include "ZHitman5.h"
#include "ZOutfit.h"

enum ECheckpointGameMode
{
    eCGM_CONTRACT = 0,
    eCGM_STORYMODE = 1,
    eCGM_MAINMENU = 2,
    eCGM_DLC = 3,
    eCGM_BENCHMARK = 4
};

struct SSceneParameters
{
    ZString sSceneResource;
    ECheckpointGameMode eGameMode;
    STokenID BonusWeapon;
    STokenID BonusOutfit;
    int32_t nCheckpointIndex;
    bool bRestoring;
    bool bUseSaveGame;
    STokenID sStartCheckpointID;
    bool bGameCompleted;
};

class ZLevelManager : public IComponentInterface
{
  public:
    /**
     * Load a scene and start it from one of its checkpoints.
     * The engine loads the scene after the current frame, in place of the scene that is running.
     * Do not call this while a scene is still loading, because it crashes the game.
     * @param p_GameMode The game mode to start the scene in.
     * @param p_SceneResource The resource ID of the scene (eg. assembly:/scenes/l01b/l01b_main.entity).
     * @param p_CheckpointIndex The index of the checkpoint in m_aCheckPoints of the scene's ZCheckPointManagerEntity.
     * @param p_StartCheckpointID The token of the checkpoint to start from, empty when starting by index.
     * @param p_BonusWeapon The bonus weapon's token, or an empty token for none.
     * @param p_BonusOutfit The bonus outfit's token, or an empty token for none.
     * @param p_Restoring Whether to place 47 at the checkpoint. The main menu passes true for any checkpoint except 0.
     * If it's false for another checkpoint, 47 starts at the first one, where the level isn't loaded.
     * @param p_UseSaveGame Whether to use the saved game. The main menu passes true for a story mission.
     */
    void SwitchToScene(
        const ECheckpointGameMode p_GameMode, const ZString& p_SceneResource, const int32_t p_CheckpointIndex,
        const STokenID& p_StartCheckpointID = STokenID(), const STokenID p_BonusWeapon = STokenID(), const STokenID p_BonusOutfit = STokenID(),
        const bool p_Restoring = false, const bool p_UseSaveGame = true
    )
    {
        Functions::ZLevelManager_SwitchToScene->Call(
            this, p_GameMode, p_SceneResource, p_CheckpointIndex, p_StartCheckpointID, p_BonusWeapon, p_BonusOutfit, p_Restoring, p_UseSaveGame
        );
    }

    /**
     * Start a story mission from one of its checkpoints, as the main menu does.
     * A mission loads only the sections that its checkpoint needs, so this starts any part of a mission.
     * @param p_SceneResource The resource ID of the mission's scene (eg. assembly:/scenes/l01b/l01b_main.entity).
     * @param p_CheckpointIndex The index of the checkpoint to start from, 0 being the start of the mission.
     */
    void StartMission(const ZString& p_SceneResource, const int32_t p_CheckpointIndex = 0)
    {
        SwitchToScene(eCGM_STORYMODE, p_SceneResource, p_CheckpointIndex, STokenID(), STokenID(), STokenID(), p_CheckpointIndex != 0);
    }

    SSceneParameters m_SceneTransitionData;            // 0x4
    PAD(0x10);                                         // 0x34
    TEntityRef<ZHitman5> m_rHitman;                    // 0x44
    PAD(0x10);                                         // 0x4C
    TEntityRef<ZOutfitManagerEntity> m_pOutfitManager; // 0x5C
    PAD(0xDC);                                         // 0x64
};

static_assert(sizeof(ZLevelManager) == 0x140);
static_assert(alignof(ZLevelManager) == 0x4);
