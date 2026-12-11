group "default" {
  targets = ["workspace"]
}

target "baseimage" {
  context    = "baseimage"
  dockerfile = "Dockerfile"
  tags       = ["registry.gitlab.com/none-group9304947/dalec-buildkit-poc/baseimage:1.0.0"]
}

target "mod-go-md2man" {
  context    = "modules/go-md2man"
  dockerfile = "dalec.yml"
  target     = "bookworm/deb"
  tags       = ["registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/go-md2man:2.0.3-1"]
}

target "mod-team-cli" {
  context    = "modules/team-cli"
  dockerfile = "dalec.yml"
  target     = "bookworm/deb"
  tags       = ["registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/team-cli:0.1.0-1"]
}

target "workspace" {
  context    = "workspace"
  dockerfile = "Dockerfile"
  tags       = ["coder-workspace:poc"]
  contexts = {
    "registry.gitlab.com/none-group9304947/dalec-buildkit-poc/baseimage:1.0.0" = "target:baseimage"
    "registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/go-md2man:2.0.3-1" = "target:mod-go-md2man"
    "registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/team-cli:0.1.0-1" = "target:mod-team-cli"
  }
  attest = [
        { type = "sbom" },
        { type = "provenance", mode = "max" }
  ]
}
