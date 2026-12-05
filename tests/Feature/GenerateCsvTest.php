<?php

use App\Commands\GenerateCsv;
use Illuminate\Filesystem\Filesystem;
use Symfony\Component\Console\Tester\CommandTester;

test('the lunch import writes the existing two-column CSV format', function () {
    $storage = sys_get_temp_dir().'/balance-sync-'.bin2hex(random_bytes(8));
    $this->app->useStoragePath($storage);

    $command = new class extends GenerateCsv {
        protected function getStudents($school, $page)
        {
            if ($school !== 6 || $page !== 1) {
                return collect();
            }

            return collect([
                ['local_id' => 'sample,identifier', '_extension_data' => [
                    '_table_extension' => ['_field' => [['value' => '12.50']]],
                ]],
                ['local_id' => 'no-balance'],
            ]);
        }
    };
    $command->setLaravel($this->app);

    try {
        $runner = new CommandTester($command);
        expect($runner->execute([]))->toBe(0);
        expect(file_get_contents($storage.'/app/uploads/import.csv'))
            ->toBe("\"sample,identifier\",12.50\n");
    } finally {
        (new Filesystem)->deleteDirectory($storage);
    }
});

test('the lunch import remains scheduled once daily', function () {
    $events = $this->app->make(\Illuminate\Console\Scheduling\Schedule::class)->events();
    $imports = array_values(array_filter(
        $events,
        fn ($event) => str_ends_with($event->command, ' make:csv'),
    ));

    expect($imports)->toHaveCount(1);
    expect($imports[0]->expression)->toBe('15 13 * * *');
});

test('the scheduler can launch a child process without contacting PowerSchool', function () {
    $event = $this->app->make(\Illuminate\Console\Scheduling\Schedule::class)
        ->exec(escapeshellarg(PHP_BINARY).' -r '.escapeshellarg('exit(0);'));

    $event->run($this->app);

    expect($event->exitCode)->toBe(0);
});
