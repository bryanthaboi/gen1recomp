-- The commands of the Frontier's own scripts (a/1/8/2), by number: the name
-- and the arguments. b is a byte and h a number as they stand, v a number or
-- the value of a variable, r a variable to change or read, w a distance.
-- Reference: pokeheartgold's frontier_script_commands_ext.c.
local names=[[
Nop End Exit ChangeMode:v ChangeModeWithTask:vv Wait:hr SetVar:rh CopyVar:rr AddVar:rv SubVar:rv
GoTo:w GoToIf:bw Call:w Return CallIf:bw PrintMessageInstant:h PrintMessage:h PrintMessageCanSpeedUp:h
CloseMessage FadeScreen:hhhh
WaitFade MenuInitStdGmm:bbbbr MenuInit:bbbbr MenuItemAdd:hh MenuItemAddWithDescription:hhh MenuExec
ListMenuInitStdGmm:bbbbr ListMenuInit:bbbbr ListMenuItemAdd:hhh ListMenuExec
ListMenuCancel YesNo:rb CompareVarToValue:vh CompareVarToVar:rr LoadObjectGfx:w RemoveObjectGfx:v
CreateObjects:w DeleteObject:v SetObjectVisible:vb Dummy39
ApplyMovement:vw WaitMovement LoadSpriteResources:w UnloadSpriteResources:v CreateSprites:w DeleteSprite:v
SetSpriteDrawFlag:vb SetSpriteFlip:v SetSpriteTranslucent:vv StartSpriteAnim:vv
StopSpriteAnim:v WaitSpriteAnim:v LaunchNamingScreen LinkSync:v ClearLinkSyncPackets ExitClubLink Random:rv
HealParty WaitButton WaitButtonOrDelay:v
Dummy60:r SetSaveVar:hv GetSaveVar:hr BattleTransition:v GetPlayerSpriteId:r CreateParticleSystem:vvv
DestroyParticleSystem:v CreateParticleEmitter:vv WaitParticles CreatePartyMonSprite:vvvhhh
DeleteMonSprite:h BrainIntro:h IncGameStat:h AddGameStat:hv AddGameScore:h CheckPlayerOrPartnerVersion0:r
ShakeMap:vvvv WaitShakeMap SetWindowDelayed:vvvvvv WaitWindowDelayed
CastleShowPoints CastleHidePoints CastlePrintPoints ClearObjectMovement:v SetObjectLookAround:vvvv PlaySE:v StopSE:v
WaitSE:v PlayFanfare:h WaitFanfare
PlayBGM:h StopBGM:h FactoryAlloc:vvv FactoryInit:v FactoryFree FactoryLaunchRentalApp FactoryEndBattle
FactoryStartBattle FactoryLaunchTradeApp FactorySetRentalParty
FactoryGenerateOpponent FactoryTradeMon FactorySetOpponentParty FactoryAction:bbbr FactoryGetBattleResult:r
FactorySendBuffer:vvr FactoryReceiveBuffer:h FactoryPrintMsg:b CreateBattleRecord SaveBattleRecord:hvvr
PlayBattleRecord DeleteBattleRecord CheckBattleRecordSlotValid:r CheckBattleRecordAiFlagsValid:r SaveGameNormal:r
SaveGameAsync:r SaveWipeExtraChunks CheckExtraSaveChunksExist:r HallUpdateSpeciesRecord:r AddWaitingIcon
RemoveWaitingIcon BufferItemName:bv BufferInt:bv BufferPlayersName:b BufferPartnersName:b BufferMoveName:bv
BufferSpeciesName:bvhb BufferTypeName:bv BufferRivalsName:b GetBattlePoints:r
GiveBattlePoints:v TakeBattlePoints:v TowerAction:hvr TowerPrintTrainerMessage:b TowerFreeData TowerStartBattle
TowerEndBattle:r TowerSendLinkMessage:vvr TowerWaitLink:hh HallAlloc:vvvv
HallInit:v HallFree HallLaunchApp HallEndBattle HallStartBattle HallAction:bbbr HallGetBattleResult:r
HallSendLinkMessage:vvr HallWaitLink:h HallPrintTrainerMessage:b
Dummy150:h CastleAlloc:vvvvvr CastleInit:v CastleFree CastleLaunchPartyApp CastleEndBattle CastleStartBattle
CastleLaunchOpponentApp CastleSetPartyBeforeBattle CastleGenerateOpponents
CastleAction:bbbr CastleGetBattleResult:r CastleSendLinkMessage:vvr CastleWaitLink:h CastleLaunchEmptyApp
CastleWaitLinkChoice:h CastleGetPoints:vr CastleSpendPoints:vv CastleAddPoints:vv CastlePrintTrainerMessage:b
LinkLobbyAlloc LinkLobbyFree LinkLobbySend:vvvr LinkLobbyWaitReceive:h LinkLobbyCheckPartnerFacility:vr
LinkLobbyRunPartyApp:vvr LinkLobbyGetPartyMenuResult:rr LinkLobbyGetPartnerChoice:r LinkLobbyAction:bbbr LinkLobbyStartTower
TowerLinkSendTrainers:r TowerLinkWaitReceive TowerFree UpdateWifiFriendDate ArcadeAlloc:vvvvvr ArcadeInit:v ArcadeFree
ArcadeEndBattle ArcadeStartBattle ArcadeSetPartyBeforeBattle
ArcadeSetPartyAfterBattle ArcadeAction:bvvr ArcadeGetBattleResult:r ArcadeSendBuffer:vvr ArcadeReceiveBuffer:h
LaunchGameBoard ArcadePrintMsg:b ArcadeSetEvent ArcadeSetItemIconVisible:vvv Dummy199
Dummy200:v SetWifiContinuousSend:v LinkLobbyWaitReceiveOrAbort:h LinkSyncOrAbort:v GetSyncAborted:r
ClearSyncAborted MenuSetAlignRight:b MenuSetAlignBottom:b
]]
local list,byName,count={},{},0
for word in names:gmatch("%S+") do
  local name,kinds=word:match("^(%w+):?(%w*)$")
  list[count]={name=name,kinds=kinds}
  byName[name]=count
  count=count+1
end
return {list=list,byName=byName,count=count}
