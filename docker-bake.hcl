group "default" {
  targets = ["workspace"]
}

target "baseimage" {
  context    = "baseimage"
  dockerfile = "Dockerfile"
  tags       = ["coder-baseimage:poc"]
}

target "mod-go-md2man" {
  context    = "modules/go-md2man"
  dockerfile = "dalec.yml"
  target     = "bookworm/deb"
  tags       = ["coder-mod-go-md2man:poc"]
}

target "mod-team-cli" {
  context    = "modules/team-cli"
  dockerfile = "dalec.yml"
  target     = "bookworm/deb"
  tags       = ["coder-mod-team-cli:poc"]
}

target "workspace" {
  context    = "workspace"
  dockerfile = "Dockerfile"
  tags       = ["coder-workspace:poc"]
  contexts = {
    "coder-baseimage:poc"    = "target:baseimage"
    "coder-mod-go-md2man:poc" = "target:mod-go-md2man"
    "coder-mod-team-cli:poc" = "target:mod-team-cli"
  }
  attest = [
        { type = "sbom" },
        { type = "provenance", mode = "max" }
  ]
}
