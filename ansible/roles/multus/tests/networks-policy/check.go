// Command check evaluates a rendered ValidatingAdmissionPolicy against pods
// described in a YAML file, the way the API server would: match conditions,
// then variables, then validations. Inputs are untyped, so this catches logic
// and runtime errors, not the API server's type checking.
package main

import (
	"fmt"
	"os"

	"cel.dev/cel-go/cel"
	"cel.dev/cel-go/ext"
	"gopkg.in/yaml.v3"
)

type expression struct {
	Name       string `yaml:"name"`
	Expression string `yaml:"expression"`
}

type policy struct {
	Spec struct {
		MatchConditions []expression `yaml:"matchConditions"`
		Variables       []expression `yaml:"variables"`
		Validations     []expression `yaml:"validations"`
	} `yaml:"spec"`
}

type podCase struct {
	Name        string            `yaml:"name"`
	Namespace   string            `yaml:"namespace"`
	Pod         string            `yaml:"pod"`
	Annotations map[string]string `yaml:"annotations"`
	Expect      string            `yaml:"expect"`
}

func load(path string, into any) {
	file, err := os.Open(path)
	if err != nil {
		panic(err)
	}
	defer file.Close()
	if err := yaml.NewDecoder(file).Decode(into); err != nil {
		panic(fmt.Sprintf("%s: %v", path, err))
	}
}

type evaluator struct{ env *cel.Env }

func (e evaluator) eval(source string, input map[string]any) (any, error) {
	ast, issues := e.env.Compile(source)
	if issues.Err() != nil {
		return nil, fmt.Errorf("compile: %w", issues.Err())
	}
	program, err := e.env.Program(ast)
	if err != nil {
		return nil, err
	}
	out, _, err := program.Eval(input)
	if err != nil {
		return nil, fmt.Errorf("runtime: %w", err)
	}
	return out.Value(), nil
}

func (e evaluator) decide(p policy, c podCase) (string, error) {
	metadata := map[string]any{}
	if c.Pod != "" {
		metadata["name"] = c.Pod
	}
	if c.Annotations != nil {
		annotations := map[string]any{}
		for key, value := range c.Annotations {
			annotations[key] = value
		}
		metadata["annotations"] = annotations
	}
	input := map[string]any{
		"object":  map[string]any{"metadata": metadata},
		"request": map[string]any{"namespace": c.Namespace},
	}
	for _, condition := range p.Spec.MatchConditions {
		matched, err := e.eval(condition.Expression, input)
		if err != nil {
			return "", fmt.Errorf("%s: %w", condition.Name, err)
		}
		if matched != true {
			return "skip", nil
		}
	}
	variables := map[string]any{}
	input["variables"] = variables
	for _, variable := range p.Spec.Variables {
		value, err := e.eval(variable.Expression, input)
		if err != nil {
			return "", fmt.Errorf("%s: %w", variable.Name, err)
		}
		variables[variable.Name] = value
	}
	for i, validation := range p.Spec.Validations {
		passed, err := e.eval(validation.Expression, input)
		if err != nil {
			return "", fmt.Errorf("validation %d: %w", i, err)
		}
		if passed != true {
			return "deny", nil
		}
	}
	return "allow", nil
}

func main() {
	if len(os.Args) != 3 {
		fmt.Fprintln(os.Stderr, "usage: check <rendered-policy.yml> <cases.yaml>")
		os.Exit(2)
	}
	var p policy
	var cases []podCase
	load(os.Args[1], &p)
	load(os.Args[2], &cases)

	env, err := cel.NewEnv(cel.OptionalTypes(), ext.Strings(),
		cel.Variable("object", cel.DynType), cel.Variable("request", cel.DynType), cel.Variable("variables", cel.DynType))
	if err != nil {
		panic(err)
	}
	failures := 0
	for _, c := range cases {
		got, err := evaluator{env}.decide(p, c)
		switch {
		case err != nil:
			failures++
			fmt.Printf("ERROR %s: %v\n", c.Name, err)
		case got != c.Expect:
			failures++
			fmt.Printf("FAIL  %s: got %s, want %s\n", c.Name, got, c.Expect)
		default:
			fmt.Printf("ok    %-5s %s\n", got, c.Name)
		}
	}
	fmt.Printf("%d cases, %d failures\n", len(cases), failures)
	if failures > 0 {
		os.Exit(1)
	}
}
