// Exercise the real D-Bus Device/verification classes without a USB sensor.
#include <fcntl.h>
#include <jinx/libevent.hpp>
#include "drv_fpc/fpc9201.cpp"

class IdleSensor : public jinx::AsyncRoutine {
    jinx::Queue<std::queue<fpc9201::FPCEvent>>* queue{};
    jinx::Queue<std::queue<fpc9201::FPCEvent>>::Get get{};
public:
    auto& operator()(jinx::Queue<std::queue<fpc9201::FPCEvent>>* events) {
        queue = events;
        async_start(&IdleSensor::wait);
        return *this;
    }
    jinx::Async wait() {
        return *this / get(queue) / &IdleSensor::consume;
    }
    jinx::Async consume() {
        const auto type = get.get_result()._type;
        if (type != fpc9201::FPCEvent::FPP_StartSensor
            && type != fpc9201::FPCEvent::FPP_StopSensor) {
            throw std::runtime_error("Unexpected fixture sensor event");
        }
        return wait();
    }
};

class FakePresence : public jinx::AsyncRoutine {
    jinx::Queue<std::queue<fpc9201::FPCEvent>>* images{};
    jinx::TaskPtr device{};
    jinx::posix::AsyncIOPosix<jinx::libevent::EventEngineLibevent>::Read read{};
    jinx::Queue<std::queue<fpc9201::FPCEvent>>::Put put{};
    fpcbio::FPCAllocator* allocator{};
    char command{};

public:
    auto& operator()(jinx::Queue<std::queue<fpc9201::FPCEvent>>* image_queue,
                     const jinx::TaskPtr& device_task, fpcbio::FPCAllocator* image_allocator) {
        images = image_queue;
        device = device_task;
        allocator = image_allocator;
        async_start(&FakePresence::wait);
        return *this;
    }

    jinx::Async wait() {
        return *this / read(STDIN_FILENO, jinx::SliceMutable{&command, 1}) / &FakePresence::dispatch;
    }

    jinx::Async dispatch() {
        using fpc9201::FPCEvent;
        if (read.get_result() == 0) {
            return async_return();
        }
        if (command == 'x') {
            async_cancel(device) >> JINX_IGNORE_RESULT;
            return async_return();
        }
        if (command == 'd') {
            return *this / put(images, FPCEvent{FPCEvent::FPP_FingerDown, {}, {}}) / &FakePresence::wait;
        }
        if (command != 'i') {
            throw std::runtime_error("Unexpected fake presence command");
        }

        // The real image path expects a 12-byte header followed by one frame.
        // A blank synthetic scan with empty storage triggers the normal retry.
        FPCEvent image{FPCEvent::FPP_Image, {}, {}};
        for (size_t left = 12 + SENSOR_WIDTH * SENSOR_HEIGHT; left != 0;) {
            auto buffer = allocator->allocate(fpcbio::FPCBufferConfig{});
            const auto bytes = std::min(left, buffer->capacity());
            std::memset(buffer->slice_for_producer().data(), 0, bytes);
            buffer->commit(bytes).abort_on(jinx::Failed_, "fixture buffer overflow");
            image._buffers.emplace_back(std::move(buffer));
            left -= bytes;
        }
        return *this / put(images, std::move(image)) / &FakePresence::wait;
    }
};

int main(int argc, char** argv) {
    using namespace jinx;
    using namespace jinx::dbus;
    using namespace jinx::usb;
    DBusError error{};
    dbus_error_init(&error);
    AsyncDBusConnection connection{dbus_bus_get(DBUS_BUS_SESSION, &error)};
    if (dbus_error_is_set(&error)) return 1;
    if (dbus_bus_request_name(connection, "net.reactivated.Fprint", 0, &error)
        != DBUS_REQUEST_NAME_REPLY_PRIMARY_OWNER) return 1;
    // Deliberately deliver unrelated owner-change signals to the Device's
    // connection, too: its listener must not drop another client's claim.
    dbus_bus_add_match(connection,
        "type='signal',interface='org.freedesktop.DBus',member='NameOwnerChanged'",
        &error);
    if (dbus_error_is_set(&error)) return 1;

    posix::MemoryProvider memory{};
    fpcbio::FPCAllocator allocator{memory};
    libevent::EventEngineLibevent engine{false};
    Loop loop{&engine};
    AsyncDBus bus{engine, connection};
    AsyncUSB usb{engine};
    record::RecordCategory config{};
    fingerpp::Manager manager{loop, bus, usb, config};
    fpc::FingerprintStorage storage{}; // Never load or save real templates.
    Queue<std::queue<fpc9201::FPCEvent>> events{0}, images{0};
    manager.start();
    loop.task_new<IdleSensor>(&events);
    auto device = loop.task_new<fpc9201::WorkerDevice>(
        &events, &images, &manager, &storage, "fixture");
    if (argc == 2 && std::string(argv[1]) == "--fake-presence") {
        if (fcntl(STDIN_FILENO, F_SETFL, O_NONBLOCK) == -1) return 1;
        loop.task_new<FakePresence>(&images, device, &allocator);
    }
    loop.run();
}
