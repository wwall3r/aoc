package main

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"

Error :: enum u8 {
	ArgsError         = 1,
	FileNotFoundError = 2,
	PartArgError      = 3,
}


main :: proc() {
	exit_code := 0
	defer os.exit(exit_code)

	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintfln("=== %v allocations not freed: ===", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintfln("- %v bytes @ %v", entry.size, entry.location)
				}
			}

			mem.tracking_allocator_destroy(&track)
		}
	}

	logger := log.create_console_logger()
	defer log.destroy_console_logger(logger)
	context.logger = logger

	err := run()

	exit_code = 0 if err == nil else int(err)

	messages := [Error]string {
		.ArgsError         = "must provide part and input, e.g.: odin run . -- 1 input",
		.PartArgError      = "Part should be either 1, 2, or 0 for both",
		.FileNotFoundError = "Failed to load file",
	}

	if err != nil {
		log.errorf("%v: %s", err, messages[err])
	}
}


run :: proc() -> (err: Error) {
	if len(os.args) < 3 {
		return .ArgsError
	}

	part, ok := strconv.parse_int(os.args[1], 10)
	if !ok || part < 0 || part > 2 {
		return .PartArgError
	}

	file := os.args[2]

	log.debug("part:", part, "file:", file)

	data, read_err := os.read_entire_file(file, context.allocator)
	if read_err != nil {
		return .FileNotFoundError
	}
	defer delete(data)

	input := string(data)

	if part == 0 || part == 1 {
		part1(input)
	}

	if part == 0 || part == 2 {
		part2(input)
	}

	return nil
}

Op :: enum {
	Append,
	Multiply,
	Divide,
	Transform,
	Octal,
	Backspace,
}

Button :: struct {
	op:     Op,
	value1: int,
	value2: int,
}

execute_op :: proc(op: Op, current, value1, value2: int) -> int {
	switch op {
	case .Append:
		return current * 10 + value1
	case .Multiply:
		return current * value1
	case .Divide:
		return current / value1
	case .Transform:
		return button_transform(current, value1, value2)
	case .Octal:
		return button_oct(current, value1, value2)
	case .Backspace:
		return current / 10
	}

	return current
}

button_transform :: proc(current, from, to: int) -> int {
	n := current
	result := 0
	exponent := 1

	if current == from do return to

	for n > 0 {
		temp := (n % 10)
		if temp == from {
			temp = to
		}

		result += temp * exponent
		n /= 10
		exponent *= 10
	}

	return result
}

button_oct :: proc(current: int, _, _: int) -> int {
	n := current
	result := 0
	exponent := 1

	for n > 0 {
		result += (n % 8) * exponent
		n /= 8
		exponent *= 10
	}

	return result
}

// There's a lot of protection here with runes vs bytes vs utf8 strings.
// In general I appreciate that, but here we're gonna tell it to fuck off so
// we can just parse the digit at a single byte index
fuck_off_parse_int :: proc(value: u8) -> int {
	// 48 is "0" in ascii
	return int(value) - 48
}

parse_buttons :: proc(input: string) -> []Button {
	lines := strings.split(input, "\n")
	defer delete(lines)

	buttons := make([dynamic]Button)

	zero_ascii_offset := 48

	for &line in lines {
		line := strings.trim_space(line)

		parts := strings.split(line, " ")
		defer delete(parts)

		for &part in parts {
			part := strings.trim_space(part)

			switch {
			case strings.contains(part, "bksp"):
				append(&buttons, Button{Op.Backspace, -1, -1})

			case strings.contains(part, "oct"):
				append(&buttons, Button{Op.Octal, -1, -1})

			case strings.contains(part, "->"):
				value1 := fuck_off_parse_int(part[1])
				value2 := fuck_off_parse_int(part[4])

				append(&buttons, Button{Op.Transform, value1, value2})

			case strings.contains(part, "/"):
				value1 := fuck_off_parse_int(part[2])
				append(&buttons, Button{Op.Divide, value1, -1})

			case strings.contains(part, "*"):
				value1 := fuck_off_parse_int(part[2])
				append(&buttons, Button{Op.Multiply, value1, -1})

			case strings.contains(part, "["):
				value1 := fuck_off_parse_int(part[1])
				append(&buttons, Button{Op.Append, value1, -1})
			}
		}
	}

	return buttons[:]
}

part1 :: proc(input: string) {
	// some tests
	assert(execute_op(Op.Octal, 0, -1, -1) == 0)
	assert(execute_op(Op.Octal, 123, -1, -1) == 173)
	assert(execute_op(Op.Octal, 173, -1, -1) == 255)

	assert(execute_op(Op.Transform, 101, 1, 8) == 808)
	assert(execute_op(Op.Transform, 0, 0, 8) == 8)
	assert(execute_op(Op.Transform, 12341234, 2, 9) == 19341934)

	assert(execute_op(Op.Backspace, 1234, -1, -1) == 123)
	assert(execute_op(Op.Backspace, 123, -1, -1) == 12)
	assert(execute_op(Op.Backspace, 12, -1, -1) == 1)
	assert(execute_op(Op.Backspace, 1, -1, -1) == 0)
	assert(execute_op(Op.Backspace, 0, -1, -1) == 0)

	start := time.now()

	buttons := parse_buttons(input)
	defer delete(buttons)

	runtime := time.since(start)
	log.info("Parsed in", runtime)

	start = time.now()

	seen := make(map[int]bool)
	defer delete(seen)

	sum := 0

	for button1 in buttons {
		for button2 in buttons {
			for button3 in buttons {
				current := 0
				current = execute_op(button1.op, current, button1.value1, button1.value2)
				current = execute_op(button2.op, current, button2.value1, button2.value2)
				current = execute_op(button3.op, current, button3.value1, button3.value2)

				if !seen[current] {
					seen[current] = true
					sum += current
				}
			}
		}
	}

	runtime = time.since(start)
	log.info("Solved in", runtime, sum)
}

part2 :: proc(input: string) {
	start := time.now()

	buttons := parse_buttons(input)
	defer delete(buttons)

	runtime := time.since(start)
	log.info("Parsed in", runtime)

	start = time.now()

	seen := make(map[int]bool)
	defer delete(seen)

	to_process := make([dynamic]int)
	defer delete(to_process)

	sum := 0
	seen[0] = true
	append(&to_process, 0)

	for len(to_process) > 0 {
		current := to_process[0]
		unordered_remove(&to_process, 0)

		sum += current

		for button in buttons {
			new_value := execute_op(button.op, current, button.value1, button.value2)

			if new_value < 10_000 && !seen[new_value] {
				seen[new_value] = true
				append(&to_process, new_value)
			}
		}
	}

	runtime = time.since(start)
	log.info("Solved in", runtime, sum)
}
