defmodule TeslaMate.ExternalFleet do
  @moduledoc """
  Builds a TeslaApi.Vehicle from environment variables for use with an
  external telemetry source.
  """

  alias TeslaApi.Vehicle

  @default_streaming_url "ws://192.168.0.118:8090/streaming/"

  @spec enabled?() :: boolean()
  def enabled? do
    System.get_env("EXTERNAL_FLEET_ENABLED", "false")
    |> String.downcase()
    |> Kernel.==("true")
  end

  @spec vehicle() :: Vehicle.t()
  def vehicle do
    %Vehicle{
      id: required_integer!("EXTERNAL_FLEET_EID"),
      vehicle_id: required_integer!("EXTERNAL_FLEET_VEHICLE_ID"),
      vin: required_string!("EXTERNAL_FLEET_VIN"),
      display_name: System.get_env("EXTERNAL_FLEET_NAME", "Tesla")
    }
  end

  @spec streaming_url() :: String.t()
  def streaming_url do
    System.get_env("EXTERNAL_FLEET_STREAMING_URL", @default_streaming_url)
  end

  defp required_string!(name) do
    case System.get_env(name) do
      nil ->
        raise ArgumentError, "missing required environment variable #{name}"

      "" ->
        raise ArgumentError, "environment variable #{name} must not be empty"

      value ->
        value
    end
  end

  defp required_integer!(name) do
    name
    |> required_string!()
    |> Integer.parse()
    |> case do
      {value, ""} ->
        value

      _ ->
        raise ArgumentError, "environment variable #{name} must be an integer"
    end
  end
end
