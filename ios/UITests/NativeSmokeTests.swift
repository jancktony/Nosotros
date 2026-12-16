import XCTest

final class NativeSmokeTests:XCTestCase {
    private var app:XCUIApplication!
    override func setUpWithError() throws {continueAfterFailure=false;app=XCUIApplication();app.launchArguments=["--native-smoke"];app.launch()}
    override func tearDownWithError() throws {app.terminate()}
    private func login(_ email:String) {
        XCTAssertTrue(app.textFields["Correo"].waitForExistence(timeout:15))
        app.textFields["Correo"].tap();app.textFields["Correo"].typeText(email)
        app.secureTextFields["Contraseña"].tap();app.secureTextFields["Contraseña"].typeText("native-local-test-only")
        app.buttons["Iniciar sesión"].tap()
        XCTAssertTrue(app.buttons["Más opciones"].waitForExistence(timeout:25))
        XCTAssertEqual(app.webViews.count,0,"La interfaz debe ser nativa")
    }
    func testPrivateAllowlistRejectsUnrelatedAccount() {
        XCTAssertTrue(app.textFields["Correo"].waitForExistence(timeout:15))
        app.textFields["Correo"].tap();app.textFields["Correo"].typeText("intruso@example.com")
        app.secureTextFields["Contraseña"].tap();app.secureTextFields["Contraseña"].typeText("native-local-test-only")
        app.buttons["Iniciar sesión"].tap()
        XCTAssertTrue(app.alerts.staticTexts["Esta aplicación es privada para ustedes dos."].waitForExistence(timeout:8))
        XCTAssertEqual(app.webViews.count,0)
    }
    func testNativeNavigationReadsExistingAndroidCollections() {
        login("jancktoni@gmail.com")
        XCTAssertTrue(app.maps.firstMatch.waitForExistence(timeout:10))
        app.buttons["Más opciones"].tap();app.buttons["Lugares"].tap()
        XCTAssertTrue(app.staticTexts["Dirección de prueba, Barranquilla"].waitForExistence(timeout:10))
        app.buttons["Más opciones"].tap();app.buttons["Historial"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","llegó a Dirección de prueba")).firstMatch.waitForExistence(timeout:10))
        app.buttons["Más opciones"].tap();app.buttons["Fotos"].tap()
        XCTAssertTrue(app.staticTexts["Recuerdo de prueba"].waitForExistence(timeout:10))
        XCTAssertEqual(app.webViews.count,0)
    }
    func testOwnerProfileWritesToExistingMemberDocument() {
        login("jancktoni@gmail.com")
        app.buttons["Más opciones"].tap();app.buttons["Perfil"].tap()
        let field=app.textFields["Tu nombre"];XCTAssertTrue(field.waitForExistence(timeout:10))
        field.tap();let text=field.value as? String ?? "";field.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:text.count));field.typeText("Nombre iOS de prueba")
        app.buttons["Guardar nombre"].tap()
        XCTAssertTrue(field.waitForExistence(timeout:5))
        XCTAssertEqual(field.value as? String,"Nombre iOS de prueba")
    }
    func testPartnerHasNoAdminEntry() {
        login("kelinherrera130323@gmail.com")
        app.buttons["Ajustes"].tap()
        XCTAssertTrue(app.navigationBars["Ajustes"].waitForExistence(timeout:10))
        app.swipeUp();app.swipeUp()
        XCTAssertFalse(app.staticTexts["Funciones y solicitudes"].exists)
        XCTAssertFalse(app.buttons["Funciones y solicitudes"].exists)
    }
}
