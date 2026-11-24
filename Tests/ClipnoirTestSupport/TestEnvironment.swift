import Foundation

package let isRunningOnCI = ProcessInfo.processInfo.environment["CI"] == "true"
