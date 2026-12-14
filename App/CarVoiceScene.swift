#if GLDRIVE_CARPLAY
import CarPlay
import UIKit

// Only included in the optional voice-based conversation build.
@MainActor final class CarVoiceScene:NSObject,CPTemplateApplicationSceneDelegate,CPInterfaceControllerDelegate {
    private var controller:CPInterfaceController?
    private var template:CPVoiceControlTemplate?
    private let voice = VoiceAssistant()
    private var visible = false
    private var ready = false
    private var presented = false

    func templateApplicationScene(_ scene:CPTemplateApplicationScene,didConnect interface:CPInterfaceController) {
        controller = interface
        interface.delegate = self
        let talk = CPListItem(text:"Ask GlDrive",detailText:nil,image:UIImage(systemName:"mic.fill"))
        talk.handler = { [weak self] _,done in
            self?.begin()
            done()
        }
        let root = CPListTemplate(title:"GlDrive",sections:[CPListSection(items:[talk])])
        interface.setRootTemplate(root,animated:false) { [weak self] success,_ in
            guard let self else { return }
            self.ready = success
            if self.visible { self.begin() }
        }
        voice.onPhase = { [weak self] phase in
            guard let self else { return }
            if phase == .ready { self.finish() }
            else { self.template?.activateVoiceControlState(withIdentifier:phase.rawValue) }
        }
    }
    func sceneDidBecomeActive(_ scene:UIScene) {
        visible = true
        begin()
    }
    func sceneWillResignActive(_ scene:UIScene) {
        visible = false
        voice.stop()
    }
    func templateApplicationScene(_ scene:CPTemplateApplicationScene,didDisconnect interface:CPInterfaceController) {
        visible = false
        ready = false
        voice.onPhase = nil
        voice.stop()
        template = nil
        presented = false
        controller = nil
    }
    private func begin() {
        guard visible,ready,!presented,let controller,controller.presentedTemplate == nil else { return }
        guard UserDefaults.standard.bool(forKey:"carDashboard"),VoiceAssistant.authorized else {
            let dismiss = CPAlertAction(title:"OK",style:.cancel) { _ in }
            let alert = CPAlertTemplate(titleVariants:["Set up GlDrive voice access on iPhone while parked."],actions:[dismiss])
            controller.presentTemplate(alert,animated:true,completion:nil)
            return
        }
        let states = VoiceAssistant.Phase.allCases.map { phase in
            let state = CPVoiceControlState(identifier:phase.rawValue,titleVariants:[phase.rawValue],image:nil,repeats:false)
            if let image = UIImage(systemName:"stop.circle.fill") {
                state.actionButtons = [CPButton(image:image) { [weak self] _ in self?.voice.stop() }]
            }
            return state
        }
        let screen = CPVoiceControlTemplate(voiceControlStates:states)
        template = screen
        presented = true
        controller.presentTemplate(screen,animated:false) { [weak self] success,_ in
            guard let self,self.template === screen else { return }
            guard success,self.visible else { self.finish(); return }
            self.voice.start(car:true)
        }
    }
    private func finish() {
        guard presented else { return }
        presented = false
        if let template,controller?.presentedTemplate === template {
            controller?.dismissTemplate(animated:false,completion:nil)
        }
        template = nil
    }
    func templateDidDisappear(_ template:CPTemplate,animated:Bool) {
        if template === self.template {
            self.template = nil
            presented = false
            voice.stop()
        }
    }
}
#endif
