import Foundation
import Network

/// 节点延迟测速（TCP 握手耗时）
enum LatencyTester {

    static func measure(host: String, port: Int, timeout: TimeInterval = 4) async -> Int? {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return nil }

        return await withCheckedContinuation { (continuation: CheckedContinuation<Int?, Never>) in
            let queue = DispatchQueue(label: "com.zaka.maomaoproxy.latency")
            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: nwPort,
                using: .tcp
            )

            let start = DispatchTime.now().uptimeNanoseconds
            var finished = false
            let lock = NSLock()

            func finish(_ value: Int?) {
                lock.lock()
                if finished {
                    lock.unlock()
                    return
                }
                finished = true
                lock.unlock()
                connection.cancel()
                continuation.resume(returning: value)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let elapsed = (DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                    finish(max(Int(elapsed), 1))
                case .failed, .cancelled:
                    finish(nil)
                default:
                    break
                }
            }

            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                finish(nil)
            }
        }
    }

    /// 并发测一批节点，边测边回调
    static func measureAll(
        nodes: [ProxyNode],
        concurrency: Int = 6,
        onResult: @escaping (UUID, Int?) -> Void
    ) async {
        var index = 0
        let total = nodes.count

        await withTaskGroup(of: (UUID, Int?).self) { group in
            var running = 0
            while index < total && running < concurrency {
                let node = nodes[index]
                index += 1
                running += 1
                group.addTask {
                    let value = await measure(host: node.server, port: node.port)
                    return (node.id, value)
                }
            }

            for await result in group {
                onResult(result.0, result.1)
                if index < total {
                    let node = nodes[index]
                    index += 1
                    group.addTask {
                        let value = await measure(host: node.server, port: node.port)
                        return (node.id, value)
                    }
                }
            }
        }
    }
}
