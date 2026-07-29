defmodule TeslaMate.ExternalFleet.Api do
  @moduledoc """
  TeslaMate API adapter for a Fleet Telemetry bridge.

  The bridge supplies the live values through the Tesla streaming protocol. The
  REST-shaped calls return the configured vehicle identity and deliberately do
  not invent vehicle measurements before the first stream update arrives. The
  initial `online` state is only a signal for Vehicle to establish streaming;
  it does not create a drive or charging session.

  TeslaApi.Stream includes the supplied compatibility token in its subscribe
  frame. This adapter does not perform OAuth or use that token for
  authentication; the Fleet Telemetry bridge is responsible for accepting the
  streaming protocol frame.
  """

  alias TeslaApi.{Auth, Vehicle}

  @external_token "external-fleet-telemetry"

  @spec get_vehicle(integer()) :: {:ok, Vehicle.t()}
  def get_vehicle(id), do: {:ok, vehicle(id)}

  @spec get_vehicle(term(), integer()) :: {:ok, Vehicle.t()}
  def get_vehicle(_name, id), do: get_vehicle(id)

  @spec get_vehicle_with_state(integer()) :: {:ok, Vehicle.t()}
  def get_vehicle_with_state(id), do: {:ok, vehicle(id)}

  @spec get_vehicle_with_state(term(), integer()) :: {:ok, Vehicle.t()}
  def get_vehicle_with_state(_name, id), do: get_vehicle_with_state(id)

  @spec stream(integer() | String.t(), (term() -> term())) :: {:ok, pid()} | {:error, term()}
  def stream(_vehicle_id, receiver) when is_function(receiver, 1) do
    TeslaApi.Stream.start_link(
      auth: %Auth{token: @external_token},
      endpoint_url: TeslaMate.ExternalFleet.streaming_url(),
      vehicle_id: TeslaMate.ExternalFleet.vehicle().vin,
      receiver: receiver
    )
  end

  @spec stream(term(), integer() | String.t(), (term() -> term())) ::
          {:ok, pid()} | {:error, term()}
  def stream(_name, vehicle_id, receiver), do: stream(vehicle_id, receiver)

  defp vehicle(id) do
    configured = TeslaMate.ExternalFleet.vehicle()

    if id == configured.id do
      %Vehicle{configured | state: "online"}
    else
      %Vehicle{configured | id: id, state: "online"}
    end
  end
end
