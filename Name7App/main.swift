import Foundation

if let exitCode = InputSourceCommand.runIfRequested(CommandLine.arguments) {
    exit(exitCode)
}
Name7App.main()
