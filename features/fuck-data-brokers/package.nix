{
  pkgs,
  lib,
  sources,
  ...
}:
pkgs.python3Packages.buildPythonApplication {
  pname = "fuck-data-brokers";
  inherit (sources.fuck-data-brokers) version src;
  pyproject = true;

  build-system = with pkgs.python3Packages; [
    hatchling
    hatch-fancy-pypi-readme
  ];

  # standard library only, so nothing goes in dependencies

  # the suite uses made-up people and brokers and touches no network, so it runs in the sandbox
  nativeCheckInputs = [pkgs.python3Packages.unittestCheckHook];
  pythonImportsCheck = ["fuck_data_brokers"];

  meta = {
    description = "Sends deletion and opt-out letters to registered data brokers from your own mailbox, and reads and chases their replies";
    homepage = "https://github.com/gary23w/f-ck_data_brokers";
    license = lib.licenses.mit;
    mainProgram = "fuck-data-brokers";
  };
}
