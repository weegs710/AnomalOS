def main [project_name?: string] {
  let projects_dir = $"($env.HOME)/claude-projects/projects"

  if ($project_name | is-empty) {
    print "Usage: ccl <project-name>"
    print ""
    print "Available projects:"
    try {
      ls $projects_dir | get name | each { |it| print ($it | path basename) }
    } catch {
      print "No projects found"
    }
    exit 1
  }

  let project_dir = $"($projects_dir)/($project_name)"

  if not ($project_dir | path exists) {
    print $"Error: Project '($project_name)' not found in ($projects_dir)"
    exit 1
  }

  cd $project_dir
  ^claude
}
