defmodule TeslaMate.ExternalFleet.ApiTest do
  use TeslaMate.VehicleCase, async: false

  import Mock

  alias TeslaMate.ExternalFleet.Api
  alias TeslaMate.Settings.CarSettings
  alias TeslaMate.Log.{Car, Update}
  alias TeslaApi.Vehicle

  setup do
    previous =
      Enum.into(
        ~w(EXTERNAL_FLEET_ENABLED EXTERNAL_FLEET_EID EXTERNAL_FLEET_VEHICLE_ID EXTERNAL_FLEET_VIN EXTERNAL_FLEET_NAME EXTERNAL_FLEET_STREAMING_URL),
        %{},
        &{&1, System.get_env(&1)}
      )

    System.put_env("EXTERNAL_FLEET_EID", "123")
    System.put_env("EXTERNAL_FLEET_VEHICLE_ID", "456")
    System.put_env("EXTERNAL_FLEET_VIN", "5YJ3E1EA7KF000001")
    System.put_env("EXTERNAL_FLEET_NAME", "Fleet car")

    on_exit(fn ->
      Enum.each(previous, fn
        {name, nil} -> System.delete_env(name)
        {name, value} -> System.put_env(name, value)
      end)
    end)

    :ok
  end

  test "returns a minimal online vehicle for both REST-shaped calls" do
    assert {:ok, %Vehicle{} = vehicle} = Api.get_vehicle(123)
    assert vehicle.id == 123
    assert vehicle.vehicle_id == 456
    assert vehicle.vin == "5YJ3E1EA7KF000001"
    assert vehicle.display_name == "Fleet car"
    assert vehicle.state == "online"
    assert vehicle.charge_state == nil
    assert Api.get_vehicle_with_state(123) == {:ok, vehicle}
  end

  test "supports TeslaMate.Api's name-prefixed arities" do
    assert {:ok, %Vehicle{state: "online"}} = Api.get_vehicle(:external, 123)
    assert {:ok, %Vehicle{state: "online"}} = Api.get_vehicle_with_state(:external, 123)

    with_mock TeslaApi.Stream, start_link: fn _opts -> {:ok, self()} end do
      assert {:ok, _pid} = Api.stream(:external, 456, fn _data -> :ok end)
    end
  end

  test "uses the configured bridge URL when opening a stream" do
    System.put_env("EXTERNAL_FLEET_STREAMING_URL", "ws://bridge.test/streaming/")

    with_mock TeslaApi.Stream,
      start_link: fn opts ->
        send(self(), {:stream_options, opts})
        {:ok, self()}
      end do
      assert {:ok, _pid} = Api.stream(456, fn _data -> :ok end)
      assert_receive {:stream_options, opts}
      assert opts[:endpoint_url] == "ws://bridge.test/streaming/"
      assert opts[:vehicle_id] == "5YJ3E1EA7KF000001"
      assert %TeslaApi.Auth{token: "external-fleet-telemetry"} = opts[:auth]
    end
  end

  test "starts the real Vehicle and opens the external stream from :start" do
    parent = self()
    names = "external_fleet_#{System.unique_integer([:positive])}"
    log_name = String.to_atom(names <> "_log")
    settings_name = String.to_atom(names <> "_settings")
    locations_name = String.to_atom(names <> "_locations")
    vehicles_name = String.to_atom(names <> "_vehicles")
    pubsub_name = String.to_atom(names <> "_pubsub")

    {:ok, _} = start_supervised({LogMock, name: log_name, pid: self(), last_update: %Update{}})
    {:ok, _} = start_supervised({SettingsMock, name: settings_name, pid: self()})
    {:ok, _} = start_supervised({LocationsMock, name: locations_name, pid: self()})
    {:ok, _} = start_supervised({VehiclesMock, name: vehicles_name, pid: self()})
    {:ok, _} = start_supervised({PubSubMock, name: pubsub_name, pid: self()})

    car = %Car{
      id: System.unique_integer([:positive]),
      eid: 123,
      vid: 456,
      vin: "5YJ3E1EA7KF000001",
      settings: %CarSettings{use_streaming_api: true}
    }

    with_mock TeslaApi.Stream,
      start_link: fn opts ->
        send(parent, {:external_stream, opts})
        {:ok, self()}
      end do
      {:ok, _} =
        start_supervised(
          {TeslaMate.Vehicles.Vehicle,
           name: String.to_atom(names),
           car: car,
           deps_api: Api,
           deps_log: {LogMock, log_name},
           deps_settings: {SettingsMock, settings_name},
           deps_locations: {LocationsMock, locations_name},
           deps_vehicles: {VehiclesMock, vehicles_name},
           deps_pubsub: {PubSubMock, pubsub_name}}
        )

      assert_receive {SettingsMock, :subscribe_to_changes}
      assert_receive {:external_stream, opts}
      assert opts[:vehicle_id] == "5YJ3E1EA7KF000001"
      assert opts[:endpoint_url] == TeslaMate.ExternalFleet.streaming_url()
      refute_receive {:start_state, ^car, :driving, _}
      refute_receive {:start_charging_process, ^car, _, _}
    end
  end
end
