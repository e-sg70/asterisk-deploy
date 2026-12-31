=head1 asterisk_manager-lib.pl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.

Functions for managing an Asterisk PBX over PJSIP, including parsing
pjsip.conf and extensions.conf, service control and CLI command execution.

Sections are parsed from the main PJSIP config file and any files pulled
in via #include directives. Each section hash records the file it came
from, so edits are written back in place, preserving comments and any
options this module does not manage.

  foreign_require("asterisk_manager");
  my @eps = asterisk_manager::list_endpoints();

=cut

BEGIN { push(@INC, ".."); };
use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
no warnings 'deprecated';
use WebminCore;
init_config();
our (%text, %config, %gconfig, $module_name, $module_root_directory,
     $module_config_directory, %in, $base_remote_user, $remote_user);

=head2 find_asterisk_command()

Returns the full path to the asterisk command, or undef if not found.

=cut
sub find_asterisk_command
{
my $cmd = $config{'asterisk_cmd'};
return undef if (!$cmd);
return $cmd if ($cmd =~ /^\// && -x $cmd);
foreach my $d (split(/:/, $ENV{'PATH'}), "/usr/sbin", "/usr/bin", "/usr/local/sbin") {
	return $d."/".$cmd if (-x $d."/".$cmd);
	}
return undef;
}

=head2 check_asterisk()

Returns an error message if the asterisk command is not installed, or
undef if everything is OK.

=cut
sub check_asterisk
{
my $cmd = &find_asterisk_command();
return !defined($cmd) ? "asterisk" : undef;
}

=head2 asterisk_version()

Returns the version string reported by the asterisk command, or undef.

=cut
sub asterisk_version
{
my $cmd = &find_asterisk_command() || return undef;
my $out = &backquote_command("$cmd -V 2>/dev/null");
if ($out =~ /([0-9]+\.[0-9]+(\.[0-9]+)*)/) {
	return $1;
	}
return undef;
}

=head2 get_service_pid()

Returns the PID of the running asterisk process, or undef if it is not
running.

=cut
sub get_service_pid
{
my $cmd = &find_asterisk_command() || return undef;
my $out = &backquote_command("$cmd -rx 'core show pid' 2>/dev/null");
if ($out =~ /PID\s*[:=]\s*([0-9]+)/i) {
	return $1;
	}
my @pids = &find_byname("asterisk");
foreach my $p (@pids) {
	return $p if ($p != $$);
	}
return undef;
}

=head2 is_running()

Returns 1 if the asterisk service is running, 0 if not.

=cut
sub is_running
{
return &get_service_pid() ? 1 : 0;
}

=head2 do_service(action)

Runs a systemd action (start, stop, restart) on the asterisk service.
Dies on failure.

=cut
sub do_service
{
my ($action) = @_;
my $unit = $config{'init_script'} || 'asterisk';
my $out = &backquote_command("systemctl $action $unit 2>&1 </dev/null");
if ($? || $out =~ /failed/i) {
	&error(&text('svc_eservice', &html_escape($unit))." : ".
	       &html_escape($out ne '' ? $out : "systemctl $action failed"));
	}
&webmin_log($action, 'service', $unit, { });
}

=head2 atboot_status()

Returns 1 if the asterisk systemd unit is enabled at boot, 0 if not,
undef if unknown.

=cut
sub atboot_status
{
my $unit = $config{'init_script'} || 'asterisk';
my $out = &backquote_command("systemctl is-enabled $unit 2>/dev/null");
return 1 if ($out =~ /^enabled/);
return 0 if ($out =~ /^(disabled|masked)/);
return undef;
}

=head2 atboot_set(enable)

Enables or disables the asterisk systemd unit at boot.

=cut
sub atboot_set
{
my ($enable) = @_;
my $unit = $config{'init_script'} || 'asterisk';
my $out = &backquote_command("systemctl ".($enable ? "enable" : "disable").
			     " $unit 2>&1 </dev/null");
if ($? || $out =~ /failed/i) {
	&error(&text('svc_eservice', &html_escape($unit))." : ".
	       &html_escape($out ne '' ? $out : 'systemctl failed'));
	}
&webmin_log($enable ? 'enable' : 'disable', 'bootup', $unit, { });
}

=head2 reload_asterisk()

Reloads the dialplan and PJSIP configuration using the asterisk CLI.

=cut
sub reload_asterisk
{
my $cmd = &find_asterisk_command() || return;
&backquote_command("$cmd -rx 'dialplan reload' >/dev/null 2>&1");
&backquote_command("$cmd -rx 'module reload res_pjsip.so' >/dev/null 2>&1");
&webmin_log('reload', 'asterisk', undef, { });
}

=head2 run_cli(command)

Runs a command in the asterisk CLI and returns its output.

=cut
sub run_cli
{
my ($cli) = @_;
my $cmd = &find_asterisk_command() || return undef;
my $q = &shell_quote($cli);
return &backquote_command("$cmd -rx $q 2>&1");
}

sub shell_quote
{
my ($s) = @_;
$s =~ s/\x27/\\\x27/g;
return "\x27$s\x27";
}

=head2 parse_ast_config(file)

Parses an Asterisk-style configuration file into a list of section hash
references. #include and #tryinclude directives are followed (up to 10
levels deep), so sections defined in included files are returned too.

Each section hash has keys :
  name     section name, without any (template) suffix
  template template suffix like + or !, or undef
  file     the file the section was read from
  line     line number of the section header within that file
  opts     list of option hashes with name, value, line and type keys

Lines outside any section are not returned, but are preserved when
editing because sections are updated in place rather than by rewriting
whole files.

=cut
sub parse_ast_config
{
my ($file, $depth, $seen) = @_;
$depth ||= 0;
$seen ||= { };
return () if ($depth > 10 || $seen->{$file}++);
my @rv;
my $cur;
my $lnum = 0;
my $lref = &read_file_lines($file, 1);
foreach my $line (@$lref) {
	$lnum++;
	my $c = $line;
	$c =~ s/;.*$//;			# strip comments
	$c =~ s/\s+$//;
	if ($c =~ /^\s*#\s*(?:try)?include\s+(.+)$/) {
		my $inc = $1;
		$inc =~ s/\s+$//;
		$inc =~ s/^["']|["']$//g;
		my @cands;
		if ($inc =~ /^[\/\\]/) {
			@cands = ( $inc );
			}
		else {
			my $based = $file;
			$based =~ s/[\/\\][^\/\\]+$//;
			@cands = ( $based."/".$inc, "/etc/asterisk/".$inc );
			}
		my $path;
		foreach my $cand (@cands) {
			if (-r $cand && $cand ne $file) {
				$path = $cand;
				last;
				}
			}
		if (defined($path)) {
			push(@rv, &parse_ast_config($path, $depth+1, $seen));
			}
		$cur = undef;
		next;
		}
	if ($c =~ /^\s*\[([^\]\(]+)\]\s*(?:\(([^)]*)\))?\s*$/) {
		$cur = { 'name' => $1, 'line' => $lnum-1, 'opts' => [ ],
			 'file' => $file,
			 'template' => defined($2) ? $2 : undef };
		push(@rv, $cur);
		next;
		}
	next if ($c !~ /\S/);
	if ($c =~ /^\s*([^=,\s]+)\s*(=>?)\s*(.*)$/) {
		my $o = { 'name' => $1, 'value' => $3, 'line' => $lnum-1,
			  'type' => $2 eq '=>' ? 'object' : 'setting' };
		push(@{$cur->{'opts'}}, $o) if (defined($cur));
		}
	}
return @rv;
}

=head2 find_section(&sections, name, [type])

Returns the first section with the given name, and (if a type is given)
whose type= option matches. Returns undef if not found.

=cut
sub find_section
{
my ($secs, $name, $type) = @_;
foreach my $s (@$secs) {
	next if ($s->{'name'} ne $name);
	return $s if (!defined($type) || &get_opt($s, 'type') eq $type);
	}
return undef;
}

=head2 get_opt(&section, name)

Returns the value of an option in a section, or undef.

=cut
sub get_opt
{
my ($sec, $name) = @_;
return undef if (!$sec);
foreach my $o (@{$sec->{'opts'}}) {
	return $o->{'value'} if ($o->{'name'} eq $name);
	}
return undef;
}

=head2 get_opt_all(&section, name)

Returns a list of all values for a repeatable option, like match=.

=cut
sub get_opt_all
{
my ($sec, $name) = @_;
return () if (!$sec);
my @rv;
foreach my $o (@{$sec->{'opts'}}) {
	push(@rv, $o->{'value'}) if ($o->{'name'} eq $name);
	}
return @rv;
}

=head2 set_opt(&section, name, value)

Sets or updates an option in a section.

=cut
sub set_opt
{
my ($sec, $name, $value) = @_;
foreach my $o (@{$sec->{'opts'}}) {
	if ($o->{'name'} eq $name) {
		$o->{'value'} = $value;
		return 1;
		}
	}
push(@{$sec->{'opts'}}, { 'name' => $name, 'value' => $value,
			  'line' => undef, 'type' => 'setting' });
return 1;
}

=head2 del_opt(&section, name)

Removes all occurrences of an option from a section.

=cut
sub del_opt
{
my ($sec, $name) = @_;
my @keep;
foreach my $o (@{$sec->{'opts'}}) {
	push(@keep, $o) if ($o->{'name'} ne $name);
	}
$sec->{'opts'} = \@keep;
return;
}

=head2 add_opt(&section, name, value)

Appends a new option line to a section, even if an option with the same
name is already present. Used for repeatable options like allow= and
match=.

=cut
sub add_opt
{
my ($sec, $name, $value) = @_;
push(@{$sec->{'opts'}}, { 'name' => $name, 'value' => $value,
			  'line' => undef, 'type' => 'setting' });
return 1;
}

=head2 list_typed_sections(&sections, type)

Returns section hashes whose type= option matches the given type (such
as endpoint or aor). Template definitions (like [foo](!)) are excluded,
but objects that inherit templates (like [bar](+)) are included.

=cut
sub list_typed_sections
{
my ($secs, $type) = @_;
my @rv;
foreach my $s (@$secs) {
	next if ($s->{'name'} =~ /^!/);
	next if (defined($s->{'template'}) && $s->{'template'} =~ /!/);
	push(@rv, $s) if (&get_opt($s, 'type') eq $type);
	}
return @rv;
}

=head2 render_ast_section(&section, [no-blank])

Returns the text lines for one section of an Asterisk config file. The
template suffix is preserved if the section has one. Unless no-blank is
set, a blank separator line is appended.

=cut
sub render_ast_section
{
my ($sec, $noblank) = @_;
my @rv;
my $hdr = "[".$sec->{'name'}."]";
if (defined($sec->{'template'}) && $sec->{'template'} ne '') {
	$hdr .= "(".$sec->{'template'}.")";
	}
push(@rv, $hdr);
foreach my $o (@{$sec->{'opts'}}) {
	push(@rv, $o->{'name'}."=".$o->{'value'});
	}
push(@rv, "") if (!$noblank);
return @rv;
}

=head2 section_bounds(file, name)

Returns the (start, end) line indexes of the named section's block
within a file, or (undef, undef). The end index is the line before the
next section header, or the last line of the file.

=cut
sub section_bounds
{
my ($file, $name) = @_;
my $lref = &read_file_lines($file, 1);
my ($start, $end);
my $lnum = 0;
foreach my $line (@$lref) {
	my $c = $line;
	$c =~ s/;.*$//;
	$c =~ s/\s+$//;
	if ($c =~ /^\s*\[([^\]\(]+?)\s*\]/) {
		my $bname = $1;
		$bname =~ s/\s+$//;
		if (defined($start)) {
			$end = $lnum;
			last;
			}
		if ($bname eq $name) {
			$start = $lnum;
			}
		}
	$lnum++;
	}
$end = scalar(@$lref) if (defined($start) && !defined($end));
return ($start, $end);
}

=head2 write_section_to_file(&section)

Writes a section back to its file in place: the existing block with the
same name is replaced, preserving all surrounding lines. If the section
does not exist in the file, it is appended at the end. Sections without
an explicit file go to the main PJSIP config file.

=cut
sub write_section_to_file
{
my ($sec) = @_;
my $file = $sec->{'file'} || $config{'config_file'};
&lock_file($file);
my $lref = &read_file_lines($file);
my ($start, $end) = &section_bounds($file, $sec->{'name'});
my @newlines = &render_ast_section($sec, 1);
if (defined($start)) {
	# Keep a blank separator line after the block, unless the next
	# line is already blank or this is the end of the file
	if ($end < scalar(@$lref) && $lref->[$end] =~ /\S/) {
		push(@newlines, "");
		}
	splice(@$lref, $start, $end-$start, @newlines);
	}
else {
	push(@$lref, "", @newlines);
	}
&flush_file_lines($file);
&unlock_file($file);
return;
}

=head2 remove_section_in_file(file, name)

Removes the first section block with the given name from a file.
Returns 1 if a block was removed, 0 if not found.

=cut
sub remove_section_in_file
{
my ($file, $name) = @_;
my ($start, $end) = &section_bounds($file, $name);
return 0 if (!defined($start));
&lock_file($file);
my $lref = &read_file_lines($file);
splice(@$lref, $start, $end-$start, ());
&flush_file_lines($file);
&unlock_file($file);
return 1;
}

=head2 remove_all_sections(name)

Removes every section with the given name, from whichever file it lives
in, until none are left. Returns the number of blocks removed.

=cut
sub remove_all_sections
{
my ($name) = @_;
my $removed = 0;
my $guard = 0;
while ($guard++ < 100) {
	my @secs = &parse_ast_config($config{'config_file'});
	my ($s) = grep { $_->{'name'} eq $name } @secs;
	last if (!$s);
	last if (!&remove_section_in_file($s->{'file'}, $name));
	$removed++;
	}
return $removed;
}

=head2 list_endpoints()

Returns a list of hash references for all non-template endpoints,
including those defined in #include'd files.

=cut
sub list_endpoints
{
my @secs = &parse_ast_config($config{'config_file'});
my @rv;
foreach my $ep (&list_typed_sections(\@secs, 'endpoint')) {
	my $id = $ep->{'name'};
	next if (&is_trunk_section(\@secs, $id));
	my $aor = &find_section(\@secs, &get_opt($ep, 'aors') || $id, 'aor');
	push(@rv, { 'id' => $id,
	       'context' => &get_opt($ep, 'context'),
	       'callerid' => &get_opt($ep, 'callerid'),
	       'codecs' => &get_opt($ep, 'allow'),
	       'transport' => &get_opt($ep, 'transport'),
	       'dtmf' => &get_opt($ep, 'dtmf_mode'),
	       'max_contacts' => $aor ? &get_opt($aor, 'max_contacts') : undef,
	       'qualify' => $aor ? &get_opt($aor, 'qualify_frequency') : undef,
	       });
	}
return @rv;
}

=head2 get_endpoint(id)

Returns a hash containing all data for one endpoint, including its auth
and AoR sections. Calls error() if the endpoint does not exist.

=cut
sub get_endpoint
{
my ($id) = @_;
my @secs = &parse_ast_config($config{'config_file'});
my $ep = &find_section(\@secs, $id, 'endpoint');
&error("Endpoint $id not found") if (!$ep);
my $auth = &find_section(\@secs, &get_opt($ep, 'auth') || $id, 'auth');
my $aor = &find_section(\@secs, &get_opt($ep, 'aors') || $id, 'aor');
return { 'id' => $id,
	 'section' => $ep,
	 'auth' => $auth,
	 'aor' => $aor,
	 'context' => &get_opt($ep, 'context'),
	 'callerid' => &get_opt($ep, 'callerid'),
	 'codecs' => &get_opt($ep, 'allow'),
	 'transport' => &get_opt($ep, 'transport'),
	 'dtmf' => &get_opt($ep, 'dtmf_mode'),
	 'username' => $auth ? &get_opt($auth, 'username') : undef,
	 'password' => $auth ? &get_opt($auth, 'password') : undef,
	 'max_contacts' => $aor ? &get_opt($aor, 'max_contacts') : undef,
	 'qualify' => $aor ? &get_opt($aor, 'qualify_frequency') : undef,
	 'rtp_symmetric' => &get_opt($ep, 'rtp_symmetric'),
	 'force_rport' => &get_opt($ep, 'force_rport'),
	 'rewrite_contact' => &get_opt($ep, 'rewrite_contact'),
	 'direct_media' => &get_opt($ep, 'direct_media'),
	 'media_encryption' => &get_opt($ep, 'media_encryption'),
	 };
}

=head2 save_endpoint(data)

Creates or updates the endpoint, auth and AoR sections for an internal
number. Existing sections are updated in place, wherever they live;
references to separately-named auth and AoR sections (like 200-auth) are
preserved. The input hash must have keys : id, create, context, callerid,
codecs, transport, dtmf, username, password, max_contacts, qualify,
remove_existing, rtp_symmetric, force_rport, rewrite_contact, direct_media,
media_encryption, ice_support.

=cut
sub save_endpoint
{
my ($d) = @_;
my $mainfile = $config{'config_file'};
my @secs = &parse_ast_config($mainfile);
my $id = $d->{'id'};

my $ep = &find_section(\@secs, $id, 'endpoint');
my $authname = $ep ? (&get_opt($ep, 'auth') || $id) : $id."-auth";
my $aorname = $ep ? (&get_opt($ep, 'aors') || $id) : $id;

if (!$ep) {
	$ep = { 'name' => $id, 'line' => undef, 'opts' => [ ],
		'file' => $mainfile };
	&set_opt($ep, 'type', 'endpoint');
	&set_opt($ep, 'aors', $aorname);
	}
&set_opt($ep, 'auth', $authname);
if ($d->{'context'} ne '') {
	&set_opt($ep, 'context', $d->{'context'});
	}
if ($d->{'callerid'} ne '') {
	&set_opt($ep, 'callerid', $d->{'callerid'});
	}
else {
	&del_opt($ep, 'callerid');
	}
&del_opt($ep, 'allow');
foreach my $c (split(/[\s,]+/, $d->{'codecs'})) {
	next if ($c !~ /\S/);
	&add_opt($ep, 'allow', $c);
	}
if (defined($d->{'transport'}) && $d->{'transport'} ne '') {
	&set_opt($ep, 'transport', $d->{'transport'});
	}
else {
	&del_opt($ep, 'transport');
	}
&set_opt($ep, 'dtmf_mode', $d->{'dtmf'}) if ($d->{'dtmf'} ne '');
&set_opt($ep, 'ice_support', $d->{'ice_support'} ne '' ?
	 $d->{'ice_support'} : 'no');
foreach my $b ('rtp_symmetric', 'force_rport', 'rewrite_contact',
	       'direct_media') {
	if (defined($d->{$b}) && $d->{$b} ne '') {
		&set_opt($ep, $b, $d->{$b});
		}
	}
if (defined($d->{'media_encryption'}) && $d->{'media_encryption'} ne '' &&
    $d->{'media_encryption'} ne 'no') {
	&set_opt($ep, 'media_encryption', $d->{'media_encryption'});
	}
else {
	&del_opt($ep, 'media_encryption');
	}

my $auth = &find_section(\@secs, $authname, 'auth');
if (!$auth) {
	$auth = { 'name' => $authname, 'line' => undef, 'opts' => [ ],
		  'file' => $mainfile };
	}
&set_opt($auth, 'type', 'auth');
&set_opt($auth, 'auth_type', 'userpass');
&set_opt($auth, 'username', $d->{'username'} ne '' ? $d->{'username'} : $id);
&set_opt($auth, 'password', $d->{'password'})
	if (defined($d->{'password'}) && $d->{'password'} ne '');

my $aor = &find_section(\@secs, $aorname, 'aor');
if (!$aor) {
	$aor = { 'name' => $aorname, 'line' => undef, 'opts' => [ ],
		 'file' => $mainfile };
	}
&set_opt($aor, 'type', 'aor');
&set_opt($aor, 'max_contacts',
	 $d->{'max_contacts'} ne '' ? $d->{'max_contacts'} : 1);
&set_opt($aor, 'remove_existing', $d->{'remove_existing'} ne '' ?
	 $d->{'remove_existing'} : 'yes')
	if (defined($d->{'remove_existing'}));
if ($d->{'qualify'} ne '') {
	&set_opt($aor, 'qualify_frequency', $d->{'qualify'});
	}
else {
	&del_opt($aor, 'qualify_frequency');
	}

# All three sections share the endpoint ID, so write them together
&write_sections_with_name([ $ep, $auth, $aor ], $id);
&write_sections_with_name([ $auth ], $authname) if ($authname ne $id);
&write_sections_with_name([ $aor ], $aorname) if ($aorname ne $id);
&reload_asterisk();
&webmin_log($d->{'create'} ? 'create' : 'modify', 'endpoint', $id, { });
return;
}

=head2 delete_endpoint(id)

Removes all sections named after the endpoint (endpoint, auth and AoR)
and the auth section referenced by the endpoint, from whichever files
they live in, then reloads PJSIP.

=cut
sub delete_endpoint
{
my ($id) = @_;
my @secs = &parse_ast_config($config{'config_file'});
my $ep = &find_section(\@secs, $id, 'endpoint');
if ($ep) {
	my $authname = &get_opt($ep, 'auth');
	my $aorname = &get_opt($ep, 'aors');
	&remove_all_sections($id);
	if (defined($authname) && $authname ne $id) {
		&remove_all_sections($authname);
		}
	if (defined($aorname) && $aorname ne $id) {
		&remove_all_sections($aorname);
		}
	}
else {
	&remove_all_sections($id);
	}
&reload_asterisk();
&webmin_log('delete', 'endpoint', $id, { });
return;
}

=head2 is_trunk_section(&sections, id)

Returns 1 if the named endpoint should be treated as a trunk by this
module : when it has a contact= option or an associated registration or
identify section, or an outbound_auth= reference.

=cut
sub is_trunk_section
{
my ($secs, $id) = @_;
my $ep = &find_section($secs, $id, 'endpoint') || return 0;
return 1 if (&get_opt($ep, 'contact'));
return 1 if (&get_opt($ep, 'outbound_auth'));
return 1 if (defined(&find_reg_section($secs, $id)));
return 1 if (defined(&find_ident_section($secs, $id)));
return 0;
}

=head2 list_trunks()

Returns a list of hash references describing all trunks found in the
PJSIP configuration (including included files).

=cut
sub list_trunks
{
my @secs = &parse_ast_config($config{'config_file'});
my @rv;
foreach my $ep (&list_typed_sections(\@secs, 'endpoint')) {
	my $id = $ep->{'name'};
	next unless (&is_trunk_section(\@secs, $id));
	my $reg = &find_reg_section(\@secs, $id);
	my $ident = &find_ident_section(\@secs, $id);
	push(@rv, { 'id' => $id,
	       'context' => &get_opt($ep, 'context'),
	       'codecs' => &get_opt($ep, 'allow'),
	       'transport' => &get_opt($ep, 'transport'),
	       'dtmf' => &get_opt($ep, 'dtmf_mode'),
	       'static' => &get_opt($ep, 'contact') ? 1 : 0,
	       'regserver' => $reg ? &get_opt($reg, 'server_uri') : undef,
	       'match' => $ident ? join(",", &get_opt_all($ident, 'match')) : undef,
	       });
	}
return @rv;
}

=head2 get_trunk(id)

Returns a hash with all trunk data for one trunk ID, including its auth
(outbound_auth), registration and identify sections.

=cut
sub get_trunk
{
my ($id) = @_;
my @secs = &parse_ast_config($config{'config_file'});
my $ep = &find_section(\@secs, $id, 'endpoint');
&error("Trunk $id not found") if (!$ep);
my $authname = &get_opt($ep, 'outbound_auth') ||
	       &get_opt($ep, 'auth') || $id."_auth";
my $auth = &find_section(\@secs, $authname, 'auth');
my $aorname = &get_opt($ep, 'aors') || $id;
my $aor = &find_section(\@secs, $aorname, 'aor');
my $reg = &find_reg_section(\@secs, $id);
my $ident = &find_ident_section(\@secs, $id);
my $host = $reg ? &reg_server_host_only($reg) :
	   $aor ? &aor_contact_host($aor) :
	   $ident ? &get_opt($ident, 'match') :
		    &get_opt($ep, 'contact');
return { 'id' => $id,
	 'section' => $ep,
	 'auth' => $auth,
	 'aor' => $aor,
	 'reg' => $reg,
	 'ident' => $ident,
	 'authname' => $authname,
	 'aorname' => $aorname,
	 'host' => $host,
	 'context' => &get_opt($ep, 'context'),
	 'from_domain' => &get_opt($ep, 'from_domain'),
	 'from_user' => &get_opt($ep, 'from_user'),
	 'codecs' => &get_opt($ep, 'allow'),
	 'transport' => &get_opt($ep, 'transport'),
	 'dtmf' => &get_opt($ep, 'dtmf_mode'),
	 'username' => $auth ? &get_opt($auth, 'username') : undef,
	 'password' => $auth ? &get_opt($auth, 'password') : undef,
	 'reguser' => $reg ? (&get_opt($reg, 'contact_user') ||
			     &reg_client_user($reg)) : undef,
	 'regserver' => $reg ? &get_opt($reg, 'server_uri') : undef,
	 'expiration' => $reg ? &get_opt($reg, 'expiration') : undef,
	 'match' => $ident ? join(",", &get_opt_all($ident, 'match')) : undef,
	 };
}

=head2 save_trunk(data)

Creates or updates a trunk following the standard provider layout:
an endpoint with outbound_auth, an auth section, an AoR with a static
contact, an optional registration and an optional identify section.
Existing sections keep their original names and files. The input hash
must have keys : id, create, static, host, port, context, from_domain,
from_user, codecs, transport, dtmf, username, password, reguser,
regserver, expiration, match, sdp_owner, send_rpid, timers.

=cut
sub save_trunk
{
my ($d) = @_;
my $mainfile = $config{'config_file'};
my @secs = &parse_ast_config($mainfile);
my $id = $d->{'id'};
my $host = $d->{'host'};
my $port = $d->{'port'} ne '' ? $d->{'port'} : 5060;

my $ep = &find_section(\@secs, $id, 'endpoint');
my $authname = $ep ? (&get_opt($ep, 'outbound_auth') ||
		      &get_opt($ep, 'auth') || $id."_auth") : $id."_auth";
my $aorname = $ep ? (&get_opt($ep, 'aors') || $id) : $id;
my $reg = &find_reg_section(\@secs, $id);
my $regname = $reg ? $reg->{'name'} : $id;
my $ident = &find_ident_section(\@secs, $id);
my $identname = $ident ? $ident->{'name'} : $id;

my $epnew = $ep ? { 'name' => $id, 'line' => undef, 'opts' => [ ],
		    'file' => $ep->{'file'} } :
		  { 'name' => $id, 'line' => undef, 'opts' => [ ],
		    'file' => $mainfile };
&set_opt($epnew, 'type', 'endpoint');
&set_opt($epnew, 'aors', $aorname);
&set_opt($epnew, 'outbound_auth', $authname) if ($d->{'password'} ne '');
if ($d->{'context'} ne '') {
	&set_opt($epnew, 'context', $d->{'context'});
	}
if ($d->{'from_domain'} ne '') {
	&set_opt($epnew, 'from_domain', $d->{'from_domain'});
	}
if ($d->{'from_user'} ne '') {
	&set_opt($epnew, 'from_user', $d->{'from_user'});
	}
&del_opt($epnew, 'allow');
foreach my $c (split(/[\s,]+/, $d->{'codecs'})) {
	next if ($c !~ /\S/);
	&add_opt($epnew, 'allow', $c);
	}
&set_opt($epnew, 'transport', $d->{'transport'})
	if (defined($d->{'transport'}) && $d->{'transport'} ne '');
&set_opt($epnew, 'dtmf_mode', $d->{'dtmf'}) if ($d->{'dtmf'} ne '');
&set_opt($epnew, 'direct_media', 'no');
&set_opt($epnew, 'rtp_symmetric', 'yes');
&set_opt($epnew, 'force_rport', 'yes');
&set_opt($epnew, 'ice_support', 'no');
&set_opt($epnew, 'send_rpid', 'yes');
&set_opt($epnew, 'timers', 'no');
&set_opt($epnew, 'sdp_owner', $d->{'sdp_owner'})
	if (defined($d->{'sdp_owner'}) && $d->{'sdp_owner'} ne '');

my $auth = &find_section(\@secs, $authname, 'auth');
$auth = { 'name' => $authname, 'line' => undef, 'opts' => [ ],
	  'file' => $auth ? $auth->{'file'} : $mainfile };
&set_opt($auth, 'type', 'auth');
&set_opt($auth, 'auth_type', 'userpass');
&set_opt($auth, 'username', $d->{'username'} ne '' ? $d->{'username'} : $id);
&set_opt($auth, 'password', $d->{'password'})
	if (defined($d->{'password'}) && $d->{'password'} ne '');

my $aor = &find_section(\@secs, $aorname, 'aor');
$aor = { 'name' => $aorname, 'line' => undef, 'opts' => [ ],
	 'file' => $aor ? $aor->{'file'} : $mainfile };
&set_opt($aor, 'type', 'aor');
my $cleanhost = $host;
	$cleanhost =~ s/^sips?:(\/\/)?//i;
$cleanhost =~ s/;.*$//;
&set_opt($aor, 'contact',
	 $port eq '5060' ? "sip:$cleanhost" : "sip:$cleanhost:$port");
&del_opt($epnew, 'contact');

my @allsecs = ( $epnew, $auth, $aor );
if ($d->{'static'}) {
	# Static trunk : put the contact directly on the endpoint
	&del_opt($epnew, 'aors');
	&set_opt($epnew, 'contact',
		 $port eq '5060' ? "sip:$cleanhost" :
				   "sip:$cleanhost:$port");
	}
if (!$d->{'static'}) {
	$reg = { 'name' => $regname, 'line' => undef, 'opts' => [ ],
		 'file' => $reg ? $reg->{'file'} : $mainfile };
	&set_opt($reg, 'type', 'registration');
	&set_opt($reg, 'transport', $d->{'transport'})
		if (defined($d->{'transport'}) && $d->{'transport'} ne '');
	&set_opt($reg, 'outbound_auth', $authname)
		if ($d->{'password'} ne '');
	&set_opt($reg, 'retry_interval', '60');
	&set_opt($reg, 'expiration', $d->{'expiration'} ne '' ?
		 $d->{'expiration'} : '300');
	&set_opt($reg, 'auth_rejection_permanent', 'yes');
	&set_opt($reg, 'contact_user', $d->{'reguser'})
		if (defined($d->{'reguser'}) && $d->{'reguser'} ne '');
	my $rhost = $d->{'regserver'} ne '' ?
		    (&reg_uri_host($d->{'regserver'}) || $host) : $host;
	$rhost =~ s/^sips?:(\/\/)?//i;
	$rhost =~ s/;.*$//;
	&set_opt($reg, 'server_uri',
		 $d->{'regserver'} ne '' ? $d->{'regserver'} :
					   "sip:$rhost");
	my $ruser = $d->{'reguser'} ne '' ? $d->{'reguser'} :
		    ($d->{'username'} ne '' ? $d->{'username'} : $id);
	&set_opt($reg, 'client_uri', "sip:".$ruser."\@".$rhost);
	push(@allsecs, $reg);
	}
else {
	if ($reg) {
		&remove_section_in_file($reg->{'file'}, $reg->{'name'});
		}
	}

if (defined($d->{'match'}) && $d->{'match'} ne '') {
	$ident = { 'name' => $identname, 'line' => undef, 'opts' => [ ],
		   'file' => $ident ? $ident->{'file'} : $mainfile };
	&set_opt($ident, 'type', 'identify');
	&set_opt($ident, 'endpoint', $id);
	&del_opt($ident, 'match');
	foreach my $m (split(/[\s,]+/, $d->{'match'})) {
		next if ($m !~ /\S/);
		&add_opt($ident, 'match', $m);
		}
	push(@allsecs, $ident);
	}
else {
	if ($ident) {
		&remove_section_in_file($ident->{'file'}, $ident->{'name'});
		}
	}

# Write all trunk sections. They may share names (plusofon endpoint/aor/
# identify all named plusofon), so group by name and write each group in
# one pass against its file.
my %byname;
foreach my $s (@allsecs) {
	push(@{$byname{$s->{'name'}}}, $s);
	}
foreach my $name (sort keys %byname) {
	&write_sections_with_name($byname{$name}, $name);
	}
&reload_asterisk();
&webmin_log($d->{'create'} ? 'create' : 'modify', 'trunk', $id, { });
return;
}

=head2 write_sections_with_name(&sections, name)

Writes all sections that share the same name (endpoint, auth and AoR
sections are commonly all named after the endpoint) back to their files
in a single pass, so the blocks replace the existing ones with those
names without overwriting each other. Sections without a matching block
in the file are appended at the end.

=cut
sub write_sections_with_name
{
my ($secs, $name) = @_;
my %byfile;
foreach my $s (@$secs) {
	next if ($s->{'name'} ne $name);
	my $f = $s->{'file'} || $config{'config_file'};
	push(@{$byfile{$f}}, $s);
	}
foreach my $f (sort keys %byfile) {
	&lock_file($f);
	my $lref = &read_file_lines($f);
	# Find all blocks with this name, recording each block's type option
	my @blocks;
	my $lnum = -1;
	my $start;
	my $btype;
	foreach my $line (@$lref) {
		$lnum++;
		my $c = $line;
		$c =~ s/;.*$//;
		$c =~ s/\s+$//;
		if ($c =~ /^\s*\[([^\]\(]+?)\s*\]/) {
			my $bname = $1;
			if (defined($start)) {
				push(@blocks, { 'start' => $start,
						'end' => $lnum,
						'type' => $btype });
				$start = undef;
				$btype = undef;
				}
			$bname =~ s/\s+$//;
			if ($bname eq $name) {
				$start = $lnum;
				$btype = undef;
				}
			}
		elsif (defined($start)) {
			if ($c =~ /^\s*type\s*=>?\s*(\S+)/) {
				$btype = $1 if (!defined($btype));
				}
			}
		}
	if (defined($start)) {
		push(@blocks, { 'start' => $start, 'end' => scalar(@$lref),
				'type' => $btype });
		}
	# Match each pending section to a block with the same type
	my @pending = @{ $byfile{$f} };
	my @replace;
	my @append;
	foreach my $sec (@pending) {
		my $stype = &get_opt($sec, 'type');
		my ($hit) = grep { !$_->{'used'} &&
				   (!defined($_->{'type'}) ||
				    $_->{'type'} eq $stype) } @blocks;
		if ($hit) {
			$hit->{'used'} = 1;
			push(@replace, [ $hit, $sec ]);
			}
		else {
			push(@append, $sec);
			}
		}
	# Apply replacements bottom-up so line numbers stay valid
	my $offset = 0;
	foreach my $pair (sort { $b->[0]->{'start'} <=> $a->[0]->{'start'} } @replace) {
		my ($block, $sec) = @$pair;
		my @lines = &render_ast_section($sec, 1);
		if ($block->{'end'} < scalar(@$lref) &&
		    $lref->[$block->{'end'}] =~ /\S/) {
			push(@lines, "");
			}
		splice(@$lref, $block->{'start'}, $block->{'end'}-$block->{'start'}, @lines);
		}
	# Append unmatched sections at the end
	foreach my $sec (@append) {
		push(@$lref, "", &render_ast_section($sec, 1));
		}
	&flush_file_lines($f);
	&unlock_file($f);
	}
return;
}


=head2 trunk_port(&trunk-data)

Extracts the SIP port from a trunk's contact or server URI, for display
in the edit form.

=cut
sub trunk_port
{
my ($d) = @_;
my $uri;
if ($d->{'aor'}) {
	$uri = &get_opt($d->{'aor'}, 'contact');
	}
elsif ($d->{'section'}) {
	$uri = &get_opt($d->{'section'}, 'contact');
	}
return '' if (!defined($uri));
$uri =~ s/^sips?:(\/\/)?//i;
$uri =~ s/[\@;].*$//;
$uri =~ s/^[^\/]*\///;
return ($uri =~ /^[^:\/]+:(\d{1,5})$/) ? $1 : '';
}

sub reg_server_host_only
{
my ($reg) = @_;
my $uri = &get_opt($reg, 'server_uri') || return undef;
return &reg_uri_host($uri);
}

sub reg_uri_host
{
my ($uri) = @_;
return undef if (!defined($uri));
my $h = $uri;
$h =~ s/^sips?:(\/\/)?//i;
$h =~ s/;.*$//;
return $h;
}

sub reg_client_user
{
my ($reg) = @_;
my $uri = &get_opt($reg, 'client_uri') || return undef;
my $u = $uri;
$u =~ s/^sips?:(\/\/)?//i;
$u =~ s/\@.*$//;
$u =~ s/;.*$//;
return $u;
}

sub reg_client_host
{
my ($reg) = @_;
my $uri = &get_opt($reg, 'client_uri') || return undef;
my $h = $uri;
$h =~ s/^sips?:(\/\/)?//i;
$h =~ s/;.*$//;
$h =~ s/.*\@//;
return $h;
}

sub aor_contact_host
{
my ($aor) = @_;
my $uri = &get_opt($aor, 'contact') || return undef;
my $h = $uri;
$h =~ s/^sips?:(\/\/)?//i;
$h =~ s/;.*$//;
return $h;
}

sub find_reg_section
{
my ($secs, $id) = @_;
my $ep = &find_section($secs, $id, 'endpoint');
my $authref = $ep ? (&get_opt($ep, 'outbound_auth') ||
		     &get_opt($ep, 'auth')) : undef;
my $aorref = $ep ? &get_opt($ep, 'aors') : undef;
foreach my $s (@$secs) {
	next if ($s->{'name'} =~ /^!/);
	next if (&get_opt($s, 'type') ne 'registration');
	return $s if (&get_opt($s, 'endpoint') eq $id);
	return $s if (defined($authref) &&
		      &get_opt($s, 'outbound_auth') eq $authref);
	}
# Fall back : a registration whose client_uri host matches the trunk's
# AoR contact host
if ($ep && $aorref) {
	my $aor = &find_section($secs, $aorref, 'aor');
	my $chost = $aor ? &aor_contact_host($aor) : undef;
	if (defined($chost)) {
		foreach my $s (@$secs) {
			next if ($s->{'name'} =~ /^!/);
			next if (&get_opt($s, 'type') ne 'registration');
			my $clhost = &reg_client_host($s);
			return $s if (defined($clhost) && $clhost eq $chost);
			}
		}
	}
return undef;
}

sub find_ident_section
{
my ($secs, $id) = @_;
foreach my $s (@$secs) {
	next if ($s->{'name'} =~ /^!/);
	return $s if (&get_opt($s, 'type') eq 'identify' &&
		      &get_opt($s, 'endpoint') eq $id);
	}
return undef;
}

=head2 delete_trunk(id)

Removes the trunk's registration and identify sections (found by
endpoint= references), then all sections named after the trunk and its
outbound_auth reference, then reloads PJSIP.

=cut
sub delete_trunk
{
my ($id) = @_;
my @secs = &parse_ast_config($config{'config_file'});
my $ep = &find_section(\@secs, $id, 'endpoint');
foreach my $s (@secs) {
	next if ($s->{'name'} =~ /^!/);
	my $t = &get_opt($s, 'type');
	next if ($t ne 'registration' && $t ne 'identify');
	next if (&get_opt($s, 'endpoint') ne $id);
	&remove_section_in_file($s->{'file'}, $s->{'name'});
	}
if ($ep) {
	my $authname = &get_opt($ep, 'outbound_auth') ||
		       &get_opt($ep, 'auth');
	&remove_all_sections($id);
	&remove_all_sections($authname)
		if (defined($authname) && $authname ne $id);
	}
else {
	&remove_all_sections($id);
	}
&reload_asterisk();
&webmin_log('delete', 'trunk', $id, { });
return;
}

=head2 list_transports()

Returns the names of all non-template transport sections in the PJSIP
configuration (including included files).

=cut
sub list_transports
{
my @secs = &parse_ast_config($config{'config_file'});
my @rv;
foreach my $s (&list_typed_sections(\@secs, 'transport')) {
	push(@rv, $s->{'name'});
	}
return @rv;
}

=head2 list_contexts([file])

Returns the names of all contexts in the dialplan file.

=cut
sub list_contexts
{
my ($file) = @_;
$file ||= $config{'extensions_file'};
my @secs = &parse_ast_config($file);
return map { $_->{'name'} } @secs;
}

=head2 list_log_files()

Returns a list of log files offered by the module, as array refs of
[ path, display-name ].

=cut
sub list_log_files
{
my @rv;
my %seen;
my $dir = $config{'log_dir'};
# Configured names first
foreach my $f (split(/[\s,]+/, $config{'log_files'})) {
	next if ($f !~ /\S/);
	my $p = "$dir/$f";
	next if ($seen{$p}++);
	push(@rv, [ $p, $f ]);
	}
# Then everything else that actually exists in the log directory
if ($dir ne '' && -d $dir) {
	opendir(my $dh, $dir);
	foreach my $f (sort(readdir($dh))) {
		next if ($f =~ /^\./);
		my $p = "$dir/$f";
		next if ($seen{$p}++);
		next if (!-f $p);
		push(@rv, [ $p, $f ]);
		}
	closedir($dh);
	}
# Extra system logs
foreach my $f (split(/[\s,]+/, $config{'syslog_files'})) {
	next if ($f !~ /\S/);
	next if ($seen{$f}++);
	push(@rv, [ $f, $f ]);
	}
return @rv;
}


=head2 list_ast_configs()

Returns the list of known Asterisk config files present on the system,
as array refs of [ path, display-name ]. Scans /etc/asterisk for *.conf
and always includes pjsip.conf and extensions.conf first.

=cut
sub list_ast_configs
{
my @rv;
my %seen;
my $dir = '/etc/asterisk';
foreach my $f ($config{'config_file'}, $config{'extensions_file'}) {
	next if (!defined($f) || $f eq '' || !-f $f);
	next if ($seen{$f}++);
	push(@rv, [ $f, ($f =~ /([^\/]+)$/)[0] ]);
	}
return @rv if (!-d $dir);
opendir(my $dh, $dir);
foreach my $f (sort(readdir($dh))) {
	next if ($f !~ /\.conf$/);
	my $p = "$dir/$f";
	next if ($seen{$p}++);
	push(@rv, [ $p, $f ]);
	}
closedir($dh);
return @rv;
}

=head2 config_included_by(file)

Returns a list of config files that #include the given file, to warn
the editor when a file is shared.

=cut
sub config_included_by
{
my ($file) = @_;
my @rv;
my $dir = '/etc/asterisk';
return @rv if (!-d $dir);
opendir(my $dh, $dir);
foreach my $f (readdir($dh)) {
	next if ($f !~ /\.conf$/);
	my $p = "$dir/$f";
	next if ($p eq $file);
	my $lref = &read_file_lines($p, 1);
	foreach my $line (@$lref) {
		if ($line =~ /^\s*#\s*(?:try)?include\s+(.+)$/ &&
		    &include_matches($1, $file)) {
			push(@rv, $p);
			last;
			}
		}
	}
closedir($dh);
return @rv;
}

sub include_matches
{
my ($inc, $file) = @_;
$inc =~ s/^["']|["']$//g;
$inc =~ s/\s+$//;
return 1 if ($inc eq $file);
# Asterisk globs: compare prefix
if ($inc =~ /[\*\?]/) {
	my $dir = $inc;
	$dir =~ s/[^\/]*[\*\?].*$//;
	$dir = "/etc/asterisk" if ($dir eq '' || !-d $dir);
	return 1 if ($file =~ /^\Q$dir\E/);
	}
return 0;
}

=head2 list_contexts_struct(file)

Parses the dialplan file and returns contexts as array refs of hashes :
name, line (header line index), start, end (block bounds in the file),
text (raw block lines) and extens (count of exten= lines).

=cut
sub list_contexts_struct
{
my ($file) = @_;
my $lref = &read_file_lines($file, 1);
my @rv;
my $cur;
my $lnum = -1;
foreach my $line (@$lref) {
	$lnum++;
	my $c = $line;
	$c =~ s/;.*$//;
	$c =~ s/\s+$//;
	if ($c =~ /^\s*\[([^\]\(]+?)\s*\]\s*$/) {
		if ($cur) {
			$cur->{'end'} = $lnum;
			push(@rv, $cur);
			}
		$cur = { 'name' => $1, 'line' => $lnum, 'start' => $lnum,
			 'extens' => 0, 'text' => '' };
		next;
		}
	next if (!$cur);
	$cur->{'extens'}++ if ($c =~ /^exten\s*=>/i);
	}
if ($cur) {
	$cur->{'end'} = scalar(@$lref);
	push(@rv, $cur);
	}
# fill text
foreach my $ctx (@rv) {
	$ctx->{'text'} = join("\n", @$lref[$ctx->{'start'}..$ctx->{'end'}-1]);
	}
return @rv;
}

=head2 read_context_block(file, name)

Returns the raw text of one context block, or undef.

=cut
sub read_context_block
{
my ($file, $name) = @_;
foreach my $ctx (&list_contexts_struct($file)) {
	return $ctx->{'text'} if ($ctx->{'name'} eq $name);
	}
return undef;
}

=head2 write_context_block(file, name, text)

Replaces the named context block with the given text, preserving the
rest of the file. Creates the context with a proper [name] header if
it does not exist yet.

=cut
sub write_context_block
{
my ($file, $name, $text) = @_;
&lock_file($file);
my $lref = &read_file_lines($file);
my ($start, $end);
my $lnum = -1;
foreach my $line (@$lref) {
	$lnum++;
	my $c = $line;
	$c =~ s/;.*$//;
	$c =~ s/\s+$//;
	if ($c =~ /^\s*\[([^\]\(]+?)\s*\]\s*$/) {
		if (defined($start)) {
			$end = $lnum;
			last;
			}
		if ($1 eq $name) {
			$start = $lnum;
			}
		}
	}
$end = scalar(@$lref) if (defined($start) && !defined($end));
my @newlines = split(/\r?\n/, $text);
# Strip a leading [name] header from the given text if present
if (@newlines && $newlines[0] =~ /^\s*\[([^\]\(]+?)\s*\]\s*$/) {
	shift(@newlines) if ($1 eq $name);
	}
# Drop trailing blank line, we add separators ourselves
pop(@newlines) if (@newlines && $newlines[-1] eq '');
if (defined($start)) {
	splice(@$lref, $start, $end-$start, "[$name]", @newlines);
	}
else {
	push(@$lref, "", "[$name]", @newlines);
	}
&flush_file_lines($file);
&unlock_file($file);
return;
}

=head2 delete_context_block(file, name)

Removes the named context block from the file. Returns 1 if removed.

=cut
sub delete_context_block
{
my ($file, $name) = @_;
my ($start, $end);
my $lref = &read_file_lines($file, 1);
my $lnum = -1;
foreach my $line (@$lref) {
	$lnum++;
	my $c = $line;
	$c =~ s/;.*$//;
	$c =~ s/\s+$//;
	if ($c =~ /^\s*\[([^\]\(]+?)\s*\]\s*$/) {
		if (defined($start)) {
			$end = $lnum;
			last;
			}
		if ($1 eq $name) {
			$start = $lnum;
			}
		}
	}
$end = scalar(@$lref) if (defined($start) && !defined($end));
return 0 if (!defined($start));
&lock_file($file);
$lref = &read_file_lines($file);
splice(@$lref, $start, $end-$start, ());
&flush_file_lines($file);
&unlock_file($file);
return 1;
}

=head2 valid_context_name(name)

Returns 1 if the name is a valid dialplan context name.

=cut
sub valid_context_name
{
my ($n) = @_;
return $n =~ /^[A-Za-z0-9_\-.]{1,79}$/ ? 1 : 0;
}

=head2 find_fail2ban_client()

Returns the full path to fail2ban-client, or undef.

=cut
sub find_fail2ban_client
{
foreach my $d (split(/:/, $ENV{'PATH'}), "/usr/bin", "/usr/local/bin",
	       "/usr/sbin") {
	return $d."/fail2ban-client" if (-x $d."/fail2ban-client");
	}
return undef;
}

=head2 fail2ban_installed()

Returns 1 if fail2ban-client and its config directory exist.

=cut
sub fail2ban_installed
{
return defined(&find_fail2ban_client()) &&
       -d ($config{'fail2ban_dir'} || '/etc/fail2ban') ? 1 : 0;
}

=head2 fail2ban_version()

Returns the fail2ban version string, or undef.

=cut
sub fail2ban_version
{
my $cli = &find_fail2ban_client() || return undef;
my $out = &backquote_command("$cli version 2>/dev/null");
return ($out =~ /([0-9]+\.[0-9]+(\.[0-9]+)*)/) ? $1 : undef;
}

=head2 f2b_logfile_key()

Returns logfile for fail2ban >= 1.0, logpath for older versions.

=cut
sub f2b_logfile_key
{
my $ver = &fail2ban_version();
if (defined($ver)) {
	my ($maj) = split(/\./, $ver);
	return $maj >= 1 ? 'logfile' : 'logpath';
	}
return 'logpath';
}

=head2 f2b_jail_status(jail)

Returns the raw output of fail2ban-client status <jail>, or undef.

=cut
sub f2b_jail_status
{
my ($jail) = @_;
my $cli = &find_fail2ban_client() || return undef;
my $out = &backquote_command("$cli status ".&shell_quote($jail).
			     " 2>/dev/null");
return $? == 0 ? $out : undef;
}

=head2 f2b_parse_status(out)

Parses fail2ban status output into a hash with keys failed, total_failed,
files, banned, total_banned and ips (array ref).

=cut
sub f2b_parse_status
{
my ($out) = @_;
my %rv;
$out //= '';
$rv{'failed'} = $1 if ($out =~ /Currently failed:\s*(\d+)/i);
$rv{'total_failed'} = $1 if ($out =~ /Total failed:\s*(\d+)/i);
if ($out =~ /File list:\s*(.+)/i) {
	$rv{'files'} = $1;
	$rv{'files'} =~ s/\s+$//;
	}
$rv{'banned'} = $1 if ($out =~ /Currently banned:\s*(\d+)/i);
$rv{'total_banned'} = $1 if ($out =~ /Total banned:\s*(\d+)/i);
if ($out =~ /Banned IP list:\s*(.+)/i) {
	my $ips = $1;
	$ips =~ s/\s+$//;
	$rv{'ips'} = [ split(/\s+/, $ips) ];
	}
return %rv;
}

=head2 f2b_jail_file(jail)

Returns the path of the first config file defining the jail (drop-ins in
jail.d first, then jail.local, then jail.conf), or undef.

=cut
sub f2b_jail_file
{
my ($jail) = @_;
my $dir = $config{'fail2ban_dir'} || '/etc/fail2ban';
my @paths;
if (-d "$dir/jail.d") {
	opendir(my $dh, "$dir/jail.d");
	foreach my $f (sort(readdir($dh))) {
		next if ($f !~ /\.conf$|\.local$/ || $f =~ /^\./);
		push(@paths, "$dir/jail.d/$f");
		}
	closedir($dh);
	}
push(@paths, "$dir/jail.local") if (-f "$dir/jail.local");
push(@paths, "$dir/jail.conf") if (-f "$dir/jail.conf");
foreach my $p (@paths) {
	my @secs = &parse_ast_config($p);
	my $sec = &find_section(\@secs, $jail);
	next if (!$sec);
	return $p;
	}
return undef;
}

=head2 f2b_jail_settings(jail)

Returns a hash with the jail's enabled, bantime, findtime, maxretry,
logpath and the file they come from, or undef if the jail is not defined
anywhere.

=cut
sub f2b_jail_settings
{
my ($jail) = @_;
my $file = &f2b_jail_file($jail);
return undef if (!$file);
my @secs = &parse_ast_config($file);
my $sec = &find_section(\@secs, $jail);
return undef if (!$sec);
return { 'file' => $file,
	 'enabled' => &get_opt($sec, 'enabled'),
	 'bantime' => &get_opt($sec, 'bantime'),
	 'findtime' => &get_opt($sec, 'findtime'),
	 'maxretry' => &get_opt($sec, 'maxretry'),
	 'logpath' => &get_opt($sec, 'logpath') ||
		      &get_opt($sec, 'logfile'),
	 };
}

=head2 f2b_write_jail(jail, params)

Writes a drop-in file jail.d/asterisk-manager.local with the jail
settings. keys of params : enable, bantime, findtime, maxretry, logpath.

=cut
sub f2b_write_jail
{
my ($jail, $p) = @_;
my $dir = $config{'fail2ban_dir'} || '/etc/fail2ban';
my $dropdir = "$dir/jail.d";
if (!-d $dropdir) {
	&make_dir($dropdir, 0755);
	}
my $file = "$dropdir/asterisk-manager.local";
my $lfkey = &f2b_logfile_key();
my @lines = ( "# Managed by Webmin asterisk_manager",
	      "[$jail]",
	      "enabled = ".($p->{'enable'} ? "true" : "false"),
	      "filter = asterisk",
	      $lfkey." = ".$p->{'logpath'} );
push(@lines, "bantime = ".$p->{'bantime'})
	if ($p->{'bantime'} ne '');
push(@lines, "findtime = ".$p->{'findtime'})
	if ($p->{'findtime'} ne '');
push(@lines, "maxretry = ".$p->{'maxretry'})
	if ($p->{'maxretry'} ne '');
&lock_file($file);
&open_tempfile(my $FILE, ">$file");
&print_tempfile($FILE, join("\n", @lines)."\n");
&close_tempfile($FILE);
&unlock_file($file);
&webmin_log('modify', 'fail2ban-jail', $jail, $p);
return $file;
}

=head2 f2b_filter_has_pjsip()

Returns 1 if filter.d/asterisk.conf contains a pjsip_distributor rule.

=cut
sub f2b_filter_has_pjsip
{
my $dir = $config{'fail2ban_dir'} || '/etc/fail2ban';
my $file = "$dir/filter.d/asterisk.conf";
return 0 if (!-f $file);
my $lref = &read_file_lines($file, 1);
foreach my $line (@$lref) {
	return 1 if ($line =~ /pjsip_distributor/);
	}
return 0;
}

=head2 f2b_filter_regex()

Returns the recommended PJSIP failregex string.

=cut
sub f2b_filter_regex
{
return "^.*?NOTICE\\[\\d+\\] res_pjsip/pjsip_distributor\\.c: Request from .* failed for ['\"]?(<HOST>)(:\\d+)?['\"]? \\(callid: .*\\) - No matching endpoint found\$";
}







=head2 f2b_add_filter_regex()

Appends the PJSIP failregex to filter.d/asterisk.conf, creating the
filter file if needed. Returns 1 if the file was changed.

=cut
sub f2b_add_filter_regex
{
# The default fail2ban asterisk filter already contains rules matching
# res_pjsip/pjsip_distributor.c "No matching endpoint found" and other
# common Asterisk attack patterns. No custom filter needed.
return 0;
}


=head2 f2b_ban(jail, ip)

Manually bans an IP in the given jail. Dies on failure.

=cut
sub f2b_ban
{
my ($jail, $ip) = @_;
my $cli = &find_fail2ban_client() || return;
&error(&text('sec_eip', &html_escape($ip))) if (!&check_ipaddress($ip));
my $out = &backquote_command("$cli set ".&shell_quote($jail).
			     " banip ".&shell_quote($ip)." 2>&1 </dev/null");
if ($? || $out =~ /error/i) {
	&error(&text('sec_eban', &html_escape($ip), &html_escape($out)));
	}
&webmin_log('ban', 'fail2ban', "$jail/$ip", { });
return;
}
=head2 f2b_reload()

Runs fail2ban-client reload, dies on failure.

=cut
sub f2b_reload
{
my $cli = &find_fail2ban_client() || return;
my $out = &backquote_command("$cli reload 2>&1 </dev/null");
if ($? || $out =~ /error/i) {
	&error(&text('sec_ef2breload', &html_escape($out ne '' ? $out :
			   'fail2ban-client reload failed')));
	}
&webmin_log('reload', 'fail2ban', undef, { });
return;
}

=head2 f2b_unban(jail, ip)

Unbans an IP in the given jail. Dies on failure.

=cut
sub f2b_unban
{
my ($jail, $ip) = @_;
my $cli = &find_fail2ban_client() || return;
&error(&text('sec_eip', &html_escape($ip))) if (!&check_ipaddress($ip));
my $out = &backquote_command("$cli set ".&shell_quote($jail).
			     " unbanip ".&shell_quote($ip)." 2>&1");
if ($? || $out =~ /error/i) {
	&error(&text('sec_eunban', &html_escape($ip), &html_escape($out)));
	}
&webmin_log('unban', 'fail2ban', "$jail/$ip", { });
return;
}

=head2 logger_has_security()

Returns 1 if the messages log channel in logger.conf includes the
security level.

=cut
sub logger_has_security
{
my $file = '/etc/asterisk/logger.conf';
return 0 if (!-f $file);
my $lref = &read_file_lines($file, 1);
foreach my $line (@$lref) {
	next if ($line =~ /^\s*;/);
	if ($line =~ /^messages\s*=>/i) {
		return 1 if ($line =~ /\bsecurity\b/i);
		return 0;
		}
	}
return 0;
}

=head2 logger_enable_security()

Adds the security level to the messages channel in logger.conf,
creating the channel if missing. Returns 1 if the file was changed.

=cut
sub logger_enable_security
{
my $file = '/etc/asterisk/logger.conf';
&error(&text('logs_efile', $file)) if (!-f $file);
&lock_file($file);
my $lref = &read_file_lines($file);
my $done = 0;
for(my $i=0; $i<@$lref; $i++) {
	next if ($lref->[$i] =~ /^\s*;/);
	if ($lref->[$i] =~ /^(messages\s*=>)(.*)$/i) {
		my $levels = $2;
		if ($levels !~ /\bsecurity\b/i) {
			$levels =~ s/\s+$//;
			$lref->[$i] = $1.$levels.",security";
			$done = 1;
			}
		else {
			$done = 0;
			}
		last;
		}
	}
if (!$done) {
	# No messages channel at all - append one
	my $hassec = 0;
	foreach my $l (@$lref) {
		$hassec = 1 if ($l =~ /^messages\s*=>/i);
		}
	if (!$hassec) {
		push(@$lref, "messages => notice,warning,error,security");
		$done = 1;
		}
	}
&flush_file_lines($file);
&unlock_file($file);
&webmin_log('modify', 'logger', 'messages+security', { }) if ($done);
return $done;
}

=head2 logger_reload()

Reloads the asterisk logger.

=cut
sub logger_reload
{
my $out = &run_cli('logger reload');
&webmin_log('reload', 'logger', undef, { });
return $out;
}

=head2 get_pjsip_scan_settings()

Returns unidentified_request_count and unidentified_request_period from
the [global] section of pjsip.conf.

=cut
sub get_pjsip_scan_settings
{
my @secs = &parse_ast_config($config{'config_file'});
my $g = &find_section(\@secs, 'global', 'global');
return { 'count' => $g ? &get_opt($g, 'unidentified_request_count') : undef,
	 'period' => $g ? &get_opt($g, 'unidentified_request_period') : undef };
}

=head2 set_pjsip_scan_settings(count, period)

Sets unidentified_request_* options in the [global] section, creating
the section if needed, then reloads PJSIP.

=cut
sub set_pjsip_scan_settings
{
my ($count, $period) = @_;
my $file = $config{'config_file'};
my @secs = &parse_ast_config($file);
my $g = &find_section(\@secs, 'global', 'global');
if (!$g) {
	$g = { 'name' => 'global', 'line' => undef, 'opts' => [ ],
	       'file' => $file };
	&set_opt($g, 'type', 'global');
	&write_section_to_file($g);
	}
&set_opt($g, 'unidentified_request_count', $count) if ($count ne '');
&set_opt($g, 'unidentified_request_period', $period) if ($period ne '');
&write_sections_with_name([ $g ], 'global');
&reload_asterisk();
&webmin_log('modify', 'pjsip-global', 'security', { });
return;
}

=head2 f2b_whitelist_file()

Returns the path of the module-managed ignoreip drop-in file.

=cut
sub f2b_whitelist_file
{
my $dir = $config{'fail2ban_dir'} || '/etc/fail2ban';
return "$dir/jail.d/asterisk-manager-ignoreip.local";
}

=head2 f2b_get_whitelist()

Returns the list of whitelisted IPs/networks from the module drop-in
plus any ignoreip set in jail.local/jail.conf (merged, deduplicated).

=cut
sub f2b_get_whitelist
{
my $dir = $config{'fail2ban_dir'} || '/etc/fail2ban';
my @rv;
my %seen;
# module drop-in first
my $mine = &f2b_whitelist_file();
if (-f $mine) {
	my $lref = &read_file_lines($mine, 1);
	foreach my $line (@$lref) {
		next if ($line =~ /^\s*#/ || $line !~ /ignoreip\s*=/);
		my $v = $line;
		$v =~ s/^.*?ignoreip\s*=\s*//;
		$v =~ s/\s+$//;
		foreach my $ip (split(/\s+/, $v)) {
			next if ($seen{$ip}++);
			push(@rv, $ip);
			}
		}
	}
# jail.local / jail.conf
foreach my $f ("$dir/jail.local", "$dir/jail.conf") {
	next if (!-f $f);
	my $lref = &read_file_lines($f, 1);
	foreach my $line (@$lref) {
		next if ($line =~ /^\s*;/ || $line =~ /^\s*#/ ||
			 $line !~ /^\s*ignoreip\s*=/);
		my $v = $line;
		$v =~ s/^.*?ignoreip\s*=\s*//;
		$v =~ s/\s+$//;
		foreach my $ip (split(/\s+/, $v)) {
			next if ($seen{$ip}++);
			push(@rv, [ $ip, $f ]);
			}
		}
	}
return @rv;
}

=head2 f2b_whitelist_add(ip)

Appends an IP or network to the module whitelist drop-in and reloads
fail2ban.

=cut
sub f2b_whitelist_add
{
my ($ip) = @_;
my $base = $ip;
$base =~ s/\/\d+$//;
&error(&text('sec_eip', &html_escape($ip)))
	if (!&check_ipaddress($base));
my $file = &f2b_whitelist_file();
&lock_file($file);
if (!-f $file) {
	&open_tempfile(my $FILE, ">$file");
	&print_tempfile($FILE, "# Managed by Webmin asterisk_manager\n".
			      "[DEFAULT]\n");
	&close_tempfile($FILE);
	}
my $lref = &read_file_lines($file);
my $found;
foreach my $line (@$lref) {
	if ($line =~ /^ignoreip\s*=\s*(.*)$/) {
		$line = "ignoreip = $1 $ip";
		$found = 1;
		last;
		}
	}
if (!$found) {
	push(@$lref, "ignoreip = $ip");
	}
&flush_file_lines($file);
&unlock_file($file);
&webmin_log('modify', 'fail2ban-whitelist', $ip, { });
return;
}

=head2 f2b_whitelist_del(ip)

Removes an entry from the module whitelist drop-in. Returns 1 if
removed. Entries from jail.local/jail.conf are not touched here.

=cut
sub f2b_whitelist_del
{
my ($ip) = @_;
my $file = &f2b_whitelist_file();
return 0 if (!-f $file);
&lock_file($file);
my $lref = &read_file_lines($file);
my $done = 0;
for(my $i=0; $i<@$lref; $i++) {
	if ($lref->[$i] =~ /^ignoreip\s*=\s*(.*)$/) {
		my @ips = grep { $_ ne $ip } split(/\s+/, $1);
		if (@ips) {
			$lref->[$i] = "ignoreip = ".join(" ", @ips);
			}
		else {
			splice(@$lref, $i, 1);
			}
		$done = 1;
		last;
		}
	}
&flush_file_lines($file);
&unlock_file($file);
&webmin_log('modify', 'fail2ban-whitelist-del', $ip, { }) if ($done);
return $done;
}

=head2 f2b_reload_quiet()

Runs fail2ban-client reload without dying on error; returns the output.

=cut
sub f2b_reload_quiet
{
my $cli = &find_fail2ban_client() || return undef;
my $out = &backquote_command("$cli reload 2>&1 </dev/null");
return $out;
}

=head2 get_asterisk_stats()

Collects runtime statistics from the running asterisk via CLI. Returns
a hash of section => raw CLI output for channels, calls, endpoints,
registrations, uptime, load and memory info.

=cut
sub get_asterisk_stats
{
my %rv;
return \%rv if (!&is_running());
$rv{'channels'} = &run_cli('core show channels count');
$rv{'calls'} = &run_cli('core show calls');
$rv{'endpoints'} = &run_cli('pjsip show endpoints');
$rv{'regs_out'} = &run_cli('pjsip show registrations');
$rv{'contacts'} = &run_cli('pjsip show contacts');
$rv{'uptime'} = &run_cli('core show uptime');
$rv{'uptime_sec'} = &run_cli('core show uptime seconds');
$rv{'version'} = &run_cli('core show version');
my $sys = &run_cli('core show sysinfo');
$rv{'sysinfo'} = $sys;
$rv{'load'} = &run_cli('core show voicemail load') if (0); # placeholder off
return \%rv;
}

=head2 parse_stat_channels(out)

Parses core show channels count output into a hash.

=cut
sub parse_stat_channels
{
my ($out) = @_;
$out //= '';
my %rv;
$rv{'active'} = $1 if ($out =~ /(\d+)\s+active\s+channel/i);
$rv{'active_calls'} = $1 if ($out =~ /(\d+)\s+active\s+call/i);
$rv{'calls_processed'} = $1 if ($out =~ /(\d+)\s+calls\s+processed/i);
return %rv;
}

=head2 parse_stat_calls(out)

Parses core show calls output.

=cut
sub parse_stat_calls
{
my ($out) = @_;
my %rv;
$rv{'total'} = $1 if ($out =~ /(\d+)\s+active\s+call/i);
$rv{'processed'} = $1 if ($out =~ /(\d+)\s+calls\s+processed/i);
return %rv;
}

=head2 count_stat(out, regex)

Counts matches of a regex in CLI output (e.g. number of "Available"
contacts).

=cut
sub count_stat
{
my ($out, $re) = @_;
$out //= '';
my $n = 0;
foreach my $l (split(/\n/, $out)) {
	$n++ if ($l =~ $re);
	}
return $n;
}

=head2 recordings_dir()

Returns the recordings directory from config.

=cut
sub recordings_dir
{
return $config{'recordings_dir'} ne '' ? $config{'recordings_dir'} :
					 '/var/spool/asterisk/monitor';
}

=head2 list_recordings([dir], [pattern])

Returns recordings as array refs of [ path, name, size, mtime, duration
estimate ]. Newest first.

=cut
sub list_recordings
{
my ($dir, $pattern) = @_;
$dir ||= &recordings_dir();
my @rv;
return () if (!-d $dir);
opendir(my $dh, $dir);
foreach my $f (sort(readdir($dh))) {
	next if ($f =~ /^\./);
	next if (defined($pattern) && $f !~ /$pattern/);
	my $p = "$dir/$f";
	if (-d $p) {
		# recurse one level into dated subdirs
		opendir(my $dh2, $p);
		foreach my $f2 (sort(readdir($dh2))) {
			next if ($f2 =~ /^\./);
			my $p2 = "$p/$f2";
			next if (!-f $p2);
			push(@rv, &recording_entry($p2, $f2));
			}
		closedir($dh2);
		}
	else {
		next if (!-f $p);
		push(@rv, &recording_entry($p, $f));
		}
	}
closedir($dh);
@rv = sort { $b->[3] <=> $a->[3] } @rv;
return @rv;
}

sub recording_entry
{
my ($path, $name) = @_;
my @st = stat($path);
return [ $path, $name, $st[7], $st[9], &recording_duration($path) ];
}

=head2 recording_duration(path)

Returns a human-readable duration estimate for a wav file based on its
size and a rough byte-rate, or 'n/a'.

=cut
sub recording_duration
{
my ($path) = @_;
my @st = stat($path);
my $size = $st[7] || 0;
# ~16000 bytes/sec for 8kHz 16-bit mono wav
return 'n/a' if ($size < 1000);
my $sec = int($size / 16000);
return $sec < 60 ? "${sec}s" : sprintf("%d:%02d", int($sec/60), $sec%60);
}

=head2 recordings_stats()

Returns [ count, total-size ] for the recordings archive.

=cut
sub recordings_stats
{
my @rec = &list_recordings();
my $total = 0;
foreach my $r (@rec) { $total += $r->[2]; }
return ( scalar(@rec), $total );
}

=head2 recordings_delete(path)

Deletes one recording file. Dies if the path escapes the recordings
directory.

=cut
sub recordings_delete
{
my ($path) = @_;
my $dir = &recordings_dir();
&error(&text('rec_eescape')) if ($path !~ /^\Q$dir\E/);
&error(&text('rec_enoexists', &html_escape($path))) if (!-f $path);
&unlink_logged($path);
&webmin_log('delete', 'recording', $path, { });
return;
}

=head2 recordings_cleanup(days)

Deletes recordings older than the given number of days. Returns the
count of deleted files and freed bytes.

=cut
sub recordings_cleanup
{
my ($days) = @_;
my $cutoff = time() - $days*86400;
my $n = 0;
my $freed = 0;
foreach my $r (&list_recordings()) {
	if ($r->[3] < $cutoff) {
		$n++;
		$freed += $r->[2];
		&unlink_logged($r->[0]);
		}
	}
&webmin_log('cleanup', 'recordings', "${days}d",
	    { 'deleted' => $n, 'freed' => $freed }) if ($n);
return ($n, $freed);
}

=head2 recording_mimetype(name)

Returns the MIME type for a recording based on its extension.

=cut
sub recording_mimetype
{
my ($name) = @_;
return 'audio/wav'   if ($name =~ /\.wav$/i);
return 'audio/x-wav' if ($name =~ /\.wav$/i);
return 'audio/gsm'   if ($name =~ /\.gsm$/i);
return 'audio/ulaw'  if ($name =~ /\.ulaw|\.au$/i);
return 'application/octet-stream';
}

=head2 recording_dialplan_snippet()

Returns the recommended dialplan snippet for automatic call recording,
using MixMonitor on the h extension / sub routine style.

=cut
sub recording_dialplan_snippet
{
my $dir = &recordings_dir();
return "[rec-sub]\nexten => s,1,Set(CDR(recordingfile)=\${UNIQUEID}.wav)\n".
       " same => n,MixMonitor(\${MIXMONITOR_FILENAME},b)\n".
       " same => n,Return()\n";
}

=head2 cdr_csv_file()

Returns the CDR CSV file path from config.

=cut
sub cdr_csv_file
{
return $config{'cdr_csv_file'} ne '' ? $config{'cdr_csv_file'} :
	       '/var/log/asterisk/cdr-csv/Master.csv';
}

=head2 parse_cdr_csv(file)

Parses the CDR Master.csv file into an array of hash refs with keys:
src, dst, dcontext, channel, dstchannel, start, answer, end, duration,
billsec, disposition, uniqueid, userfield. Handles quoted CSV fields and
embedded commas. Returns () if the file is missing.

=cut
sub parse_cdr_csv
{
my ($file) = @_;
return () if (!-f $file);
my @rv;
my $lref = &read_file_lines($file, 1);
foreach my $line (@$lref) {
	# Robust CSV parse respecting quotes
	my @f;
	my $field = "";
	my $in_q = 0;
	my $rest = $line;
	while (length($rest)) {
		my $ch = substr($rest, 0, 1);
		if ($ch eq '"' && !$in_q) { $in_q = 1; $rest = substr($rest, 1); next; }
		if ($ch eq '"' && $in_q) {
			if (substr($rest,1,1) eq '"') {
				$field .= '"'; $rest = substr($rest, 2); next;
				}
			$in_q = 0; $rest = substr($rest, 1); next;
			}
		if ($ch eq ',' && !$in_q) {
			push(@f, $field); $field = ""; $rest = substr($rest, 1); next;
			}
		$field .= $ch; $rest = substr($rest, 1);
		}
	push(@f, $field);
	next if (scalar(@f) < 15);
	next if ($f[8] !~ /^\d{4}-\d{2}-\d{2}/);	# skip headers/garbage
	push(@rv, { 'accountcode' => $f[0],
		    'src' => $f[1],
		    'dst' => $f[2],
		    'dcontext' => $f[3],
		    'channel' => $f[4],
		    'dstchannel' => $f[5],
		    'lastapp' => $f[6],
		    'lastdata' => $f[7],
		    'start' => $f[8],
		    'answer' => $f[9],
		    'end' => $f[10],
		    'duration' => $f[11],
		    'billsec' => $f[12],
		    'disposition' => $f[13],
		    'amaflags' => $f[14],
		    'uniqueid' => $f[15],
		    'userfield' => $f[16],
		    });
	}
return @rv;
}

=head2 parse_cdr_line(line)

Parses one CSV line (used by the MySQL exporter).

=cut
sub parse_cdr_line
{
my ($line) = @_;
my @recs = &parse_cdr_csv_text($line);
return $recs[0];
}

=head2 parse_cdr_csv_text(text)

Parses multi-line CDR CSV text.

=cut
sub parse_cdr_csv_text
{
my ($text) = @_;
my @rv;
foreach my $line (split(/\n/, $text)) {
	next if ($line !~ /\S/);
	my @f;
	my $field = "";
	my $in_q = 0;
	my $rest = $line;
	while (length($rest)) {
		my $ch = substr($rest, 0, 1);
		if ($ch eq '"' && !$in_q) { $in_q = 1; $rest = substr($rest, 1); next; }
		if ($ch eq '"' && $in_q) {
			if (substr($rest,1,1) eq '"') {
				$field .= '"'; $rest = substr($rest, 2); next;
				}
			$in_q = 0; $rest = substr($rest, 1); next;
			}
		if ($ch eq ',' && !$in_q) {
			push(@f, $field); $field = ""; $rest = substr($rest, 1); next;
			}
		$field .= $ch; $rest = substr($rest, 1);
		}
	push(@f, $field);
	next if (scalar(@f) < 15);
	next if ($f[8] !~ /^\d{4}-\d{2}-\d{2}/);
	push(@rv, { 'accountcode' => $f[0], 'src' => $f[1], 'dst' => $f[2],
		    'dcontext' => $f[3], 'channel' => $f[4], 'dstchannel' => $f[5],
		    'lastapp' => $f[6], 'lastdata' => $f[7], 'start' => $f[8],
		    'answer' => $f[9], 'end' => $f[10], 'duration' => $f[11],
		    'billsec' => $f[12], 'disposition' => $f[13],
		    'amaflags' => $f[14], 'uniqueid' => $f[15], 'userfield' => $f[16] });
	}
return @rv;
}

=head2 cdr_mysql_query(where, [limit])

Queries the MySQL asteriskcdrdb cdr table. Returns an array of hashes
with the same keys as parse_cdr_csv, or dies with an error if the mysql
client or credentials are not configured.

=cut
sub cdr_mysql_query
{
my ($where, $limit) = @_;
my $cmd = $config{'cdr_mysql_cmd'} ne '' ? $config{'cdr_mysql_cmd'} : 'mysql';
$cmd = &find_mysql_client() if ($cmd eq 'mysql');
&error(&text('cdr_emysql')) if (!defined($cmd));
my $db = $config{'cdr_mysql_db'} || 'asteriskcdrdb';
my $user = $config{'cdr_mysql_user'};
my $pass = $config{'cdr_mysql_pass'};
&error(&text('cdr_emysqlcred')) if (!defined($user) || $user eq '');
my $q = "SELECT start,answer,end,src,dst,dcontext,channel,dstchannel,".
	"lastapp,lastdata,duration,billsec,disposition,uniqueid,userfield ".
	"FROM cdr".($where ne '' ? " WHERE $where" : "").
	(defined($limit) && $limit ne '' ? " LIMIT ".int($limit) : "");
my $mq = $q;
$mq =~ s/'/'"'"'/g;
my $full = &shell_quote("$cmd -u$user".
	(defined($pass) && $pass ne '' ? " -p'$pass'" : "").
	" -N -B -e ".&shell_quote("USE $db; $mq;"));
my $out = &backquote_command("$full 2>&1");
&error(&text('cdr_emysqlerr', &html_escape($out))) if ($?);
my @rv;
foreach my $line (split(/\n/, $out)) {
	my @f = split(/\t/, $line, -1);
	next if (scalar(@f) < 15);
	push(@rv, { 'start' => $f[0], 'answer' => $f[1], 'end' => $f[2],
		    'src' => $f[3], 'dst' => $f[4], 'dcontext' => $f[5],
		    'channel' => $f[6], 'dstchannel' => $f[7], 'lastapp' => $f[8],
		    'lastdata' => $f[9], 'duration' => $f[10], 'billsec' => $f[11],
		    'disposition' => $f[12], 'uniqueid' => $f[13],
		    'userfield' => $f[14] });
	}
return @rv;
}

sub find_mysql_client
{
foreach my $d (split(/:/, $ENV{'PATH'}), "/usr/bin", "/usr/local/bin") {
	return $d."/mysql" if (-x $d."/mysql");
	}
return undef;
}

=head2 cdr_direction(&rec, &internal-patterns)

Determines call direction: internal / inbound / outbound, based on
whether src and dst match the internal number patterns (built from the
configured PJSIP endpoints).

=cut
sub cdr_direction
{
my ($rec, $internals) = @_;
my $src_int = 0;
my $dst_int = 0;
foreach my $pat (@$internals) {
	$src_int = 1 if ($rec->{'src'} =~ /^$pat$/);
	$dst_int = 1 if ($rec->{'dst'} =~ /^$pat$/);
	}
return 'internal' if ($src_int && $dst_int);
return 'outbound' if ($src_int);
return 'inbound';
}

=head2 cdr_internal_patterns()

Builds regex patterns for internal numbers from the configured PJSIP
endpoints (list_endpoints ids).

=cut
sub cdr_internal_patterns
{
my @pats;
foreach my $e (&list_endpoints()) {
	my $id = $e->{'id'};
	next if ($id =~ /^trunk|plusofon/i);
	push(@pats, quotemeta($id)) if ($id =~ /^\d+$/);
	}
return \@pats;
}

=head2 cdr_filter(&recs, filters)

Filters CDR records by hash filters : date_from, date_to, number,
direction, disposition.

=cut
sub cdr_filter
{
my ($recs, $f) = @_;
my @rv;
foreach my $r (@$recs) {
	if ($f->{'date_from'} ne '' &&
	    $r->{'start'} lt $f->{'date_from'}) { next; }
	if ($f->{'date_to'} ne '' &&
	    $r->{'start'} gt $f->{'date_to'}."~") { next; }
	if ($f->{'number'} ne '' &&
	    $r->{'src'} !~ /\Q$f->{'number'}\E/ &&
	    $r->{'dst'} !~ /\Q$f->{'number'}\E/) { next; }
	if ($f->{'disposition'} ne '' &&
	    $r->{'disposition'} ne $f->{'disposition'}) { next; }
	push(@rv, $r);
	}
return @rv;
}

=head2 cdr_summary(&recs, &internals)

Returns a summary hash : total, answered, noanswer, busy, failed,
total_billsec, avg_billsec, by-direction counts.

=cut
sub cdr_summary
{
my ($recs, $internals) = @_;
my %rv = ( 'total' => 0, 'answered' => 0, 'noanswer' => 0, 'busy' => 0,
	   'failed' => 0, 'total_billsec' => 0,
	   'inbound' => 0, 'outbound' => 0, 'internal' => 0,
	   'total_wait' => 0, 'total_talk' => 0 );
foreach my $r (@$recs) {
	$rv{'total'}++;
	my $disp = $r->{'disposition'};
	if ($disp eq 'ANSWERED') { $rv{'answered'}++; }
	elsif ($disp eq 'NO ANSWER') { $rv{'noanswer'}++; }
	elsif ($disp eq 'BUSY') { $rv{'busy'}++; }
	else { $rv{'failed'}++; }
	my $dir = &cdr_direction($r, $internals);
	$rv{$dir}++;
	$rv{'total_billsec'} += $r->{'billsec'};
	$rv{'total_talk'} += $r->{'billsec'};
	$rv{'total_wait'} += ($r->{'duration'} - $r->{'billsec'});
	}
$rv{'avg_billsec'} = $rv{'answered'} > 0 ?
	int($rv{'total_billsec'} / $rv{'answered'}) : 0;
return %rv;
}

=head2 cdr_top(&recs, key, limit)

Returns the top N values for a key (src or dst) with counts, as array
refs of [ value, count, billsec-sum ].

=cut
sub cdr_top
{
my ($recs, $key, $limit) = @_;
my %cnt;
my %bill;
foreach my $r (@$recs) {
	next if (!defined($r->{$key}) || $r->{$key} eq '');
	$cnt{$r->{$key}}++;
	$bill{$r->{$key}} += $r->{'billsec'};
	}
my @rv = map { [ $_, $cnt{$_}, $bill{$_} ] }
	 sort { $cnt{$b} <=> $cnt{$a} } (keys %cnt);
return @rv[0..($limit-1)] if (scalar(@rv) > $limit);
return @rv;
}

=head2 cdr_hourly(&recs)

Returns a 24-element array with call counts per start hour.

=cut
sub cdr_hourly
{
my ($recs) = @_;
my @rv = (0) x 24;
foreach my $r (@$recs) {
	if ($r->{'start'} =~ /^\d{4}-\d{2}-\d{2}\s+(\d{2}):/) {
		$rv[$1]++;
		}
	}
return @rv;
}

=head2 cdr_format_duration(seconds)

Formats seconds as H:MM:SS.

=cut
sub cdr_format_duration
{
my ($s) = @_;
return '0:00' if (!defined($s) || $s eq '' || $s < 0);
return sprintf("%d:%02d:%02d", int($s/3600), int(($s%3600)/60), $s%60);
}

=head2 confbridge_file()

Returns the confbridge.conf path.

=cut
sub confbridge_file
{
return '/etc/asterisk/confbridge.conf';
}

=head2 list_conferences()

Returns conferences managed by this module from confbridge.conf. Each
conference is identified by marker comments:
;asterisk_manager:conference=NAME
followed by bridge, user (normal), user (admin), menu sections. Returns
array of hashes with keys : name, number, max_members, pin, record,
announce, sample_rate, video.

=cut
sub list_conferences
{
my $file = &confbridge_file();
return () if (!-f $file);
my @rv;
my $cur;
my $lref = &read_file_lines($file, 1);
foreach my $line (@$lref) {
	if ($line =~ /;\s*asterisk_manager:conference=(\S+)(?:\s+number=(\S+))?/) {
		$cur = { 'name' => $1, 'number' => defined($2) ? $2 : "" };
		push(@rv, $cur);
		next;
		}
	next if (!defined($cur) || $cur->{'done'});
	if ($line =~ /^number\s*=\s*(\S+)/)      { $cur->{'number'} = $1; }
	elsif ($line =~ /^max_members\s*=\s*(\d+)/) { $cur->{'max_members'} = $1; }
	elsif ($line =~ /^record_conference\s*=\s*(\S+)/) { $cur->{'record'} = $1; }
	elsif ($line =~ /^internal_sample_rate\s*=\s*(\d+)/) { $cur->{'sample_rate'} = $1; }
	elsif ($line =~ /;\s*asterisk_manager:end/) { $cur->{'done'} = 1; }
	}
return @rv;
}

=head2 get_conference(name)

Returns conference data or undef.

=cut
sub get_conference
{
my ($name) = @_;
foreach my $c (&list_conferences()) {
	return $c if ($c->{'name'} eq $name);
	}
return undef;
}

=head2 render_conference(&conf)

Returns the confbridge.conf lines for one conference : marker, bridge,
normal user, admin user, menu sections and end marker.

=cut
sub render_conference
{
my ($c) = @_;
my @rv;
push(@rv, ";asterisk_manager:conference=$c->{'name'} number=$c->{'number'}");
push(@rv, "[$c->{'name'}]");
push(@rv, "type=bridge");
push(@rv, "max_members=".($c->{'max_members'} ne '' ? $c->{'max_members'} : 20));
push(@rv, "record_conference=".($c->{'record'} ? "yes" : "no"));
push(@rv, "internal_sample_rate=".($c->{'sample_rate'} ne '' ?
				    $c->{'sample_rate'} : 'auto'));
push(@rv, "");
my $name = $c->{'name'};
push(@rv, "[".$name."_user]");
push(@rv, "type=user");
push(@rv, "announce_join_leave=".($c->{'announce'} ? "yes" : "no"));
push(@rv, "music_on_hold_when_empty=yes");
push(@rv, "");
push(@rv, "[".$name."_admin]");
push(@rv, "type=user");
push(@rv, "admin=yes");
push(@rv, "announce_user_count=yes");
push(@rv, "");
push(@rv, "[".$name."_menu]");
push(@rv, "type=menu");
push(@rv, "*1=toggle_mute");
push(@rv, "*4=decrease_volume");
push(@rv, "*6=increase_volume");
push(@rv, "*9=leave");
push(@rv, "");
push(@rv, ";asterisk_manager:end");
return @rv;
}

=head2 save_conference(data)

Creates or updates a conference in confbridge.conf. The old marker
block is replaced; the new one appended if absent. Also writes the
dialplan extensions into the [conferences] context.

=cut
sub save_conference
{
my ($d) = @_;
my $file = &confbridge_file();
&error(&text('logs_efile', $file)) if (!-f $file);
my $name = $d->{'name'};

my $block = join("\n", &render_conference({
	'name' => $name,
	'number' => $d->{'number'},
	'max_members' => $d->{'max_members'},
	'record' => $d->{'record'},
	'announce' => $d->{'announce'},
	'sample_rate' => $d->{'sample_rate'},
	}));

&lock_file($file);
my $lref = &read_file_lines($file);
my ($start, $end);
my $lnum = -1;
foreach my $line (@$lref) {
	$lnum++;
	if ($line =~ /;\s*asterisk_manager:conference=\Q$name\E/) {
		$start = $lnum;
		next;
		}
	if (defined($start) && $line =~ /;\s*asterisk_manager:end/) {
		$end = $lnum + 1;
		last;
		}
	}
if (defined($start)) {
	splice(@$lref, $start, $end-$start, split(/\n/, $block));
	}
else {
	push(@$lref, "", split(/\n/, $block));
	}
&flush_file_lines($file);
&unlock_file($file);

# Dialplan: rebuild the [conferences] context keeping all conferences
# except this one, then append the fresh extension block
my $dpfile = $config{'extensions_file'};
my $pinext = $d->{'pin'} ne '' ?
	     "same => n,Authenticate($d->{'pin'})\n" : "";
my $ext =
	"exten => $d->{'number'},1,Answer()\n".
	$pinext.
	"same => n,ConfBridge($name,$name,$name\_user,$name\_menu)\n".
	"same => n,Hangup()\n".
	"exten => $d->{'number'}a,1,Answer()\n".
	($d->{'pin'} ne '' ? "same => n,Authenticate($d->{'pin'})\n" : "").
	"same => n,ConfBridge($name,$name,$name\_admin,$name\_menu)\n".
	"same => n,Hangup()\n";
my $oldctx = &read_context_block($dpfile, 'conferences');
if (!defined($oldctx)) {
	# Context does not exist yet - create it with our extensions
	&write_context_block($dpfile, 'conferences', $ext);
	}
else {
	my @rebuilt = ( "[conferences]" );
	my $inblock = 0;
	foreach my $l (split(/\n/, $oldctx)) {
		next if ($l =~ /^\s*\[conferences\]\s*$/);
		if ($l =~ /^exten => ([^,]+),/) {
			$inblock = ($1 eq $d->{'number'} ||
				    $1 eq $d->{'number'}.'a');
			}
		push(@rebuilt, $l) if (!$inblock);
		}
	push(@rebuilt, $ext);
	&write_context_block($dpfile, 'conferences', join("\n", @rebuilt));
	}
&webmin_log($d->{'create'} ? 'create' : 'modify', 'conference', $name, { });
return;
}

=head2 delete_conference(name)

Removes the conference block from confbridge.conf and its extensions
from the [conferences] dialplan context.

=cut
sub delete_conference
{
my ($name) = @_;
my $num;
foreach my $c (&list_conferences()) {
	if ($c->{'name'} eq $name) { $num = $c->{'number'}; }
	}
my $file = &confbridge_file();
if (-f $file) {
	&lock_file($file);
	my $lref = &read_file_lines($file);
	my ($start, $end);
	my $lnum = -1;
	foreach my $line (@$lref) {
		$lnum++;
		if ($line =~ /;\s*asterisk_manager:conference=\Q$name\E/) {
			$start = $lnum;
			next;
			}
		if (defined($start) && $line =~ /;\s*asterisk_manager:end/) {
			$end = $lnum + 1;
			last;
			}
		}
	if (defined($start)) {
		splice(@$lref, $start, $end-$start, ());
		&flush_file_lines($file);
		}
	&unlock_file($file);
	}
# remove extensions from [conferences]
my $dpfile = $config{'extensions_file'};
my $oldctx = &read_context_block($dpfile, 'conferences');
if (defined($oldctx)) {
	my @lines = split(/\n/, $oldctx);
	my @rebuilt = ( "[conferences]" );
	my $inblock = 0;
	foreach my $l (@lines) {
		next if ($l =~ /^\s*\[conferences\]\s*$/);
		if ($l =~ /^exten => ([^,]+),/) {
			$inblock = ($num ne '' &&
				    ($1 eq $num || $1 eq $num.'a'));
			}
		push(@rebuilt, $l) if (!$inblock);
		}
	&write_context_block($dpfile, 'conferences', join("\n", @rebuilt));
	}
&reload_confbridge();
&reload_dialplan_only();
&webmin_log('delete', 'conference', $name, { });
return;
}

=head2 reload_confbridge()

Reloads app_confbridge.

=cut
sub reload_confbridge
{
&run_cli('module reload app_confbridge.so');
&webmin_log('reload', 'confbridge', undef, { });
return;
}

=head2 reload_dialplan_only()

Reloads just the dialplan.

=cut
sub reload_dialplan_only
{
&run_cli('dialplan reload');
return;
}

=head2 confbridge_live_list()

Returns raw output of confbridge list.

=cut
sub confbridge_live_list
{
return &run_cli('confbridge list');
}

=head2 confbridge_live_list_confs()

Returns raw output of confbridge list conferences.

=cut
sub confbridge_live_list_confs
{
return &run_cli('confbridge list conferences');
}

=head2 confbridge_lock(name, on)

Locks or unlocks a live conference.

=cut
sub confbridge_lock
{
my ($name, $on) = @_;
&run_cli('confbridge '.($on ? 'lock' : 'unlock').' '.&shell_quote($name));
&webmin_log($on ? 'lock' : 'unlock', 'conference', $name, { });
return;
}

=head2 confbridge_kick(name, channel)

Kicks a participant.

=cut
sub confbridge_kick
{
my ($name, $channel) = @_;
&run_cli('confbridge kick '.&shell_quote($name).' '.
	 &shell_quote($channel));
&webmin_log('kick', 'conference', "$name/$channel", { });
return;
}

=head2 confbridge_mute(name, channel, on)

Mutes or unmutes a participant.

=cut
sub confbridge_mute
{
my ($name, $channel, $on) = @_;
&run_cli('confbridge mute '.($on ? '' : 'unmute ').' '.&shell_quote($name).
	 ' '.&shell_quote($channel)) if 0;
&run_cli('confbridge '.($on ? 'mute' : 'unmute').' '.&shell_quote($name).
	 ' '.&shell_quote($channel));
&webmin_log($on ? 'mute' : 'unmute', 'conference', "$name/$channel", { });
return;
}

=head2 backup_dir()

Returns the directory where module backups are stored.

=cut
sub backup_dir
{
return '/var/lib/asterisk_manager/backups';
}

=head2 backup_create([comment])

Creates a tar.gz backup of /etc/asterisk (plus this module's managed
extras) into backup_dir(). Returns [ file, size ].

=cut
sub backup_create
{
my ($comment) = @_;
my $dir = &backup_dir();
&execute_command("mkdir -p ".&shell_quote($dir));
&error(&text('logs_efile', $dir)) if (!-d $dir);
my @lt = localtime();
my $stamp = sprintf("%04d%02d%02d-%02d%02d%02d",
		    $lt[5]+1900, $lt[4]+1, $lt[3], $lt[2], $lt[1], $lt[0]);
my $file = "$dir/asterisk-config-$stamp.tar.gz";
my $out = &backquote_command("tar czf ".&shell_quote($file).
			     " -C / etc/asterisk 2>&1");
if ($? || !-f $file) {
	&error(&text('bkp_ecreate', &html_escape($out ne '' ? $out :
			   'tar failed')));
	}
# Store a comment sidecar
if (defined($comment) && $comment ne '') {
	$comment =~ s/[\r\n]//g;
	&lock_file("$file.txt");
	&open_tempfile(my $FILE, ">$file.txt");
	&print_tempfile($FILE, $comment."\n");
	&close_tempfile($FILE);
	&unlock_file("$file.txt");
	}
my @st = stat($file);
&webmin_log('create', 'backup', $file, { 'size' => $st[7] });
return [ $file, $st[7] ];
}

=head2 list_backups()

Returns backups as array refs of [ file, name, size, mtime, comment ].

=cut
sub list_backups
{
my $dir = &backup_dir();
my @rv;
return () if (!-d $dir);
opendir(my $dh, $dir);
foreach my $f (sort(readdir($dh))) {
	next if ($f !~ /\.tar\.gz$/);
	my $p = "$dir/$f";
	my @st = stat($p);
	my $comment = '';
	if (-f "$p.txt") {
		$comment = &read_file_contents("$p.txt");
		$comment =~ s/\s+$//;
		}
	push(@rv, [ $p, $f, $st[7], $st[9], $comment ]);
	}
closedir($dh);
@rv = sort { $b->[3] <=> $a->[3] } @rv;
return @rv;
}

=head2 backup_restore(file)

Restores a backup tarball over / (it contains etc/asterisk/...).
Dies on tar failure. Caller must reload asterisk afterwards.

=cut
sub backup_restore
{
my ($file) = @_;
my $dir = &backup_dir();
&error(&text('bkp_enoexists', &html_escape($file)))
	if ($file !~ /^\Q$dir\E/ || !-f $file);
my $out = &backquote_command("tar xzf ".&shell_quote($file).
			     " -C / 2>&1");
if ($?) {
	&error(&text('bkp_erestore', &html_escape($out)));
	}
&webmin_log('restore', 'backup', $file, { });
return;
}

=head2 backup_delete(file)

Deletes a backup and its comment sidecar.

=cut
sub backup_delete
{
my ($file) = @_;
my $dir = &backup_dir();
&error(&text('bkp_enoexists', &html_escape($file)))
	if ($file !~ /^\Q$dir\E/ || !-f $file);
&unlink_logged($file);
&unlink_logged("$file.txt") if (-f "$file.txt");
&webmin_log('delete', 'backup', $file, { });
return;
}

=head2 rtp_port_range()

Returns [ start, end ] from rtp.conf, or defaults 10000-20000.

=cut
sub rtp_port_range
{
my @secs = &parse_ast_config('/etc/asterisk/rtp.conf') if (-f '/etc/asterisk/rtp.conf');
my $g = @secs ? &find_section(\@secs, 'general') : undef;
return ( &get_opt($g, 'rtpstart') || 10000,
	 &get_opt($g, 'rtpend') || 20000 );
}

=head2 ufw_installed()

Returns 1 if the ufw command exists.

=cut
sub ufw_installed
{
foreach my $d (split(/:/, $ENV{'PATH'}), "/usr/bin", "/usr/sbin") {
	return 1 if (-x $d."/ufw");
	}
return 0;
}

=head2 ufw_status()

Returns raw output of ufw status verbose, or undef.

=cut
sub ufw_status
{
return undef if (!&ufw_installed());
my $out = &backquote_command("ufw status verbose 2>&1");
return $? == 0 ? $out : undef;
}

=head2 ufw_port_open(port, proto)

Returns 1 if the port/proto pair appears in ufw status output.

=cut
sub ufw_port_open
{
my ($port, $proto) = @_;
my $st = &ufw_status();
return 0 if (!defined($st));
foreach my $l (split(/\n/, $st)) {
	if ($l =~ /^\Q$port\E\/$proto\s+/i || $l =~ /^\Q$port\E:$port\/$proto/i) {
		return 1 if ($l =~ /ALLOW/i);
		}
	}
return 0;
}

=head2 ufw_allow(port, proto, comment)

Adds a ufw allow rule.

=cut
sub ufw_allow
{
my ($port, $proto, $comment) = @_;
return if (&ufw_port_open($port, $proto));
my $out = &backquote_command("ufw allow $port/$proto comment ".
			     &shell_quote($comment)." 2>&1 </dev/null");
if ($? || $out =~ /(error|could not)/i) {
	&error(&text('fw_eallow', "$port/$proto", &html_escape($out)));
	}
&webmin_log('allow', 'firewall', "$port/$proto", { });
return;
}

=head2 voicemail_file()

Returns the voicemail.conf path.

=cut
sub voicemail_file
{
return '/etc/asterisk/voicemail.conf';
}

=head2 list_voicemail_boxes(context)

Returns mailbox hashes from voicemail.conf for a context (default
'default'): mailbox => pin, name, email, pager, attach, tz...
Format inside a context: 100 => 1234,Ivan Ivanov,ivan@x.ru,,attach=yes|tz=european|delete=yes

=cut
sub list_voicemail_boxes
{
my ($context) = @_;
$context ||= 'default';
my $file = &voicemail_file();
return () if (!-f $file);
my @secs = &parse_ast_config($file);
my $sec = &find_section(\@secs, $context);
return () if (!$sec);
my @rv;
foreach my $o (@{$sec->{'opts'}}) {
	next if ($o->{'name'} eq 'include');
	# mailbox => pin,name,email,pager,options
	if ($o->{'value'} =~ /^([^,]*),([^,]*),([^,]*),([^,]*)(?:,(.*))?$/) {
		push(@rv, { 'mailbox' => $o->{'name'},
			    'pin' => $1, 'name' => $2,
			    'email' => $3, 'pager' => $4,
			    'options' => $5 || '' });
		}
	}
return @rv;
}

=head2 get_voicemail_box(context, mailbox)

Returns one mailbox hash or undef.

=cut
sub get_voicemail_box
{
my ($context, $mailbox) = @_;
foreach my $b (&list_voicemail_boxes($context)) {
	return $b if ($b->{'mailbox'} eq $mailbox);
	}
return undef;
}

=head2 save_voicemail_box(context, data)

Creates or updates a mailbox line in the context section of
voicemail.conf, creating the context if needed.

=cut
sub save_voicemail_box
{
my ($context, $d) = @_;
$context ||= 'default';
my $file = &voicemail_file();
&error(&text('logs_efile', $file)) if (!-f $file);
my @opts;
push(@opts, "attach=$d->{'attach'}") if ($d->{'attach'});
push(@opts, "delete=$d->{'delete'}") if ($d->{'delete'});
push(@opts, "tz=$d->{'tz'}") if ($d->{'tz'} ne '');
my $line = "$d->{'mailbox'} => ".
	   "$d->{'pin'},$d->{'fullname'},$d->{'email'},,".
	   join("|", @opts);
&lock_file($file);
my @secs = &parse_ast_config($file);
my $sec = &find_section(\@secs, $context);
if (!$sec) {
	&lock_file($file) if (!$FileLock::locked{$file});
	my $lref = &read_file_lines($file);
	push(@$lref, "", "[$context]");
	&flush_file_lines($file);
	&unlock_file($file);
	@secs = &parse_ast_config($file);
	$sec = &find_section(\@secs, $context);
	}
# find existing line number for this mailbox
my $lref = &read_file_lines($file);
my $start = $sec->{'line'} + 1;
my $replace = -1;
for(my $i=$start; $i<scalar(@$lref); $i++) {
	last if ($lref->[$i] =~ /^\s*\[/);
	if ($lref->[$i] =~ /^\s*\Q$d->{'mailbox'}\E\s*=>/) {
		$replace = $i;
		last;
		}
	}
if ($replace >= 0) {
	$lref->[$replace] = $line;
	}
else {
	# insert after the last mailbox line of the section
	my $insert = $start;
	for(my $i=$start; $i<scalar(@$lref); $i++) {
		last if ($lref->[$i] =~ /^\s*\[/);
		if ($lref->[$i] =~ /\S/) { $insert = $i+1; }
		}
	splice(@$lref, $insert, 0, $line);
	}
&flush_file_lines($file);
&unlock_file($file);
&reload_voicemail();
&webmin_log($d->{'create'} ? 'create' : 'modify', 'voicemail',
	    "$context/$d->{'mailbox'}", { });
return;
}

=head2 delete_voicemail_box(context, mailbox)

Removes a mailbox line from voicemail.conf.

=cut
sub delete_voicemail_box
{
my ($context, $mailbox) = @_;
$context ||= 'default';
my $file = &voicemail_file();
&lock_file($file);
my @secs = &parse_ast_config($file);
my $sec = &find_section(\@secs, $context);
if ($sec) {
	my $lref = &read_file_lines($file);
	my $start = $sec->{'line'} + 1;
	for(my $i=$start; $i<scalar(@$lref); $i++) {
		last if ($lref->[$i] =~ /^\s*\[/);
		if ($lref->[$i] =~ /^\s*\Q$mailbox\E\s*=>/) {
			splice(@$lref, $i, 1);
			last;
			}
		}
	&flush_file_lines($file);
	}
&unlock_file($file);
&reload_voicemail();
&webmin_log('delete', 'voicemail', "$context/$mailbox", { });
return;
}

=head2 reload_voicemail()

Reloads the voicemail module.

=cut
sub reload_voicemail
{
&run_cli('module reload app_voicemail.so');
return;
}

=head2 voicemail_folders(context, mailbox)

Returns folder stats (folder => count) from the spool directory.

=cut
sub voicemail_folders
{
my ($context, $mailbox) = @_;
my $base = "/var/spool/asterisk/voicemail/$context/$mailbox";
my %rv;
return %rv if (!-d $base);
opendir(my $dh, $base);
foreach my $d (sort(readdir($dh))) {
	next if ($d =~ /^\./);
	next if (!-d "$base/$d");
	opendir(my $dh2, "$base/$d");
	my $n = 0;
	foreach my $f (readdir($dh2)) {
		$n++ if ($f =~ /\.txt$/);
		}
	closedir($dh2);
	$rv{$d} = $n;
	}
closedir($dh);
return %rv;
}

=head2 queue_file()

Returns queues.conf path.

=cut
sub queue_file
{
return '/etc/asterisk/queues.conf';
}

=head2 list_queues()

Returns queue hashes from queues.conf (non-template sections).

=cut
sub list_queues
{
my $file = &queue_file();
return () if (!-f $file);
my @secs = &parse_ast_config($file);
my @rv;
foreach my $s (&list_typed_sections(\@secs, 'queue')) {
	push(@rv, { 'name' => $s->{'name'},
	       'strategy' => &get_opt($s, 'strategy') || 'ringall',
	       'timeout' => &get_opt($s, 'timeout') || 15,
	       'wrapuptime' => &get_opt($s, 'wrapuptime') || 5,
	       'musicclass' => &get_opt($s, 'musicclass') || 'default',
	       'maxcalls' => &get_opt($s, 'maxcalls'),
	       'members' => [ map { $_->{'value'} }
			      grep { $_->{'name'} eq 'member' }
			      @{$s->{'opts'}} ],
	       'section' => $s });
	}
return @rv;
}

=head2 get_queue(name)

Returns one queue hash or undef.

=cut
sub get_queue
{
my ($name) = @_;
foreach my $q (&list_queues()) {
	return $q if ($q->{'name'} eq $name);
	}
return undef;
}

=head2 save_queue(data)

Creates or updates a queue section in queues.conf, then reloads queues.

=cut
sub save_queue
{
my ($d) = @_;
my $file = &queue_file();
&error(&text('logs_efile', $file)) if (!-f $file);
my $name = $d->{'name'};
my @secs = &parse_ast_config($file);
my $sec = &find_section(\@secs, $name, 'queue');
my $q;
if (!$sec) {
	$q = { 'name' => $name, 'line' => undef, 'opts' => [ ],
	       'file' => $file };
	}
else {
	$q = { 'name' => $name, 'line' => undef, 'opts' => [ ],
	       'file' => $sec->{'file'} };
	}
&set_opt($q, 'type', 'queue');
&set_opt($q, 'strategy', $d->{'strategy'}) if ($d->{'strategy'} ne '');
&set_opt($q, 'timeout', $d->{'timeout'}) if ($d->{'timeout'} ne '');
&set_opt($q, 'wrapuptime', $d->{'wrapuptime'}) if ($d->{'wrapuptime'} ne '');
&set_opt($q, 'musicclass', $d->{'musicclass'}) if ($d->{'musicclass'} ne '');
&set_opt($q, 'maxcalls', $d->{'maxcalls'}) if ($d->{'maxcalls'} ne '');
&del_opt($q, 'member');
foreach my $m (@{$d->{'members'}}) {
	next if ($m !~ /\S/);
	&add_opt($q, 'member', $m);
	}
&write_sections_with_name([ $q ], $name);
&reload_queues();
&webmin_log($d->{'create'} ? 'create' : 'modify', 'queue', $name, { });
return;
}

=head2 delete_queue(name)

Removes a queue section.

=cut
sub delete_queue
{
my ($name) = @_;
my $file = &queue_file();
if (-f $file) {
	&lock_file($file);
	my $lref = &read_file_lines($file);
	my ($start, $end);
	my $lnum = -1;
	foreach my $line (@$lref) {
		$lnum++;
		my $cc = $line;
		$cc =~ s/;.*$//;
		if ($cc =~ /^\s*\[([^\]\(]+?)\s*\]\s*$/) {
			if (defined($start)) { $end = $lnum; last; }
			$start = $lnum if ($1 eq $name);
			}
		}
	$end = scalar(@$lref) if (defined($start) && !defined($end));
	if (defined($start)) {
		splice(@$lref, $start, $end-$start, ());
		&flush_file_lines($file);
		}
	&unlock_file($file);
	}
&reload_queues();
&webmin_log('delete', 'queue', $name, { });
return;
}

=head2 reload_queues()

Reloads queue config and dialplan.

=cut
sub reload_queues
{
&run_cli('queue reload all');
return;
}

=head2 queue_live_status(name)

Returns raw output of queue show <name>.

=cut
sub queue_live_status
{
my ($name) = @_;
return &run_cli('queue show '.&shell_quote($name));
}

=head2 ivr_context_name(name)

Returns the dialplan context name for an IVR.

=cut
sub ivr_context_name
{
my ($name) = @_;
return "ivr-$name";
}

=head2 list_ivrs()

Returns IVR hashes by scanning the dialplan for contexts named
ivr-NAME, each with keys name, context, extens count and text.

=cut
sub list_ivrs
{
my $file = $config{'extensions_file'};
return () if (!-f $file);
my @rv;
foreach my $ctx (&list_contexts_struct($file)) {
	next if ($ctx->{'name'} !~ /^ivr-(.+)$/);
	push(@rv, { 'name' => $1, 'context' => $ctx->{'name'},
		    'extens' => $ctx->{'extens'}, 'text' => $ctx->{'text'} });
	}
return @rv;
}

=head2 get_ivr(name)

Returns one IVR hash or undef.

=cut
sub get_ivr
{
my ($name) = @_;
foreach my $i (&list_ivrs()) {
	return $i if ($i->{'name'} eq $name);
	}
return undef;
}

=head2 build_ivr_context(data)

Builds the extensions text for an IVR from structured data:
greeting (sound name), timeout, retries, operator ext,
options list of [ digit, target ], invalid target, timeout target.

=cut
sub build_ivr_context
{
my ($d) = @_;
my $ctx = &ivr_context_name($d->{'name'});
my @lines = ( "exten => s,1,Answer()" );
if ($d->{'greeting'} ne '') {
	push(@lines, " same => n,Background($d->{'greeting'})");
	}
push(@lines, " same => n,WaitExten($d->{'timeout'})");
foreach my $o (@{$d->{'options'}}) {
	next if ($o->[0] eq '' || $o->[1] eq '');
	push(@lines, "exten => $o->[0],1,Goto($o->[1],s,1)");
	}
if ($d->{'invalid'} ne '') {
	push(@lines, "exten => i,1,Playback(invalid)");
	push(@lines, " same => n,Goto($d->{'invalid'},s,1)");
	}
if ($d->{'timeout_target'} ne '') {
	push(@lines, "exten => t,1,Goto($d->{'timeout_target'},s,1)");
	}
if ($d->{'operator'} ne '') {
	push(@lines, "exten => 0,1,Goto($d->{'operator'},s,1)");
	}
return join("\n", @lines);
}

=head2 save_ivr(data)

Writes the IVR context into the dialplan (create or replace).

=cut
sub save_ivr
{
my ($d) = @_;
my $file = $config{'extensions_file'};
&error(&text('logs_efile', $file)) if (!-f $file);
my $ctx = &build_ivr_context($d);
&write_context_block($file, &ivr_context_name($d->{'name'}), $ctx);
&reload_dialplan_only();
&webmin_log($d->{'create'} ? 'create' : 'modify', 'ivr', $d->{'name'}, { });
return;
}

=head2 delete_ivr(name)

Removes the IVR context from the dialplan.

=cut
sub delete_ivr
{
my ($name) = @_;
my $file = $config{'extensions_file'};
&delete_context_block($file, &ivr_context_name($name));
&reload_dialplan_only();
&webmin_log('delete', 'ivr', $name, { });
return;
}

=head2 ivr_add_to_context(target-context, name, greeting)

Adds an include => ivr-NAME and the IVR extension entry point into an
existing context.

=cut
sub ivr_add_entry_to
{
my ($target, $name, $exten) = @_;
$exten ||= 's';
my $file = $config{'extensions_file'};
my $ctx = &ivr_context_name($name);
my $old = &read_context_block($file, $target);
&error(&text('ctx_enoexists', &html_escape($target))) if (!defined($old));
my @lines = split(/\n/, $old);
my @rebuilt = ( "[$target]" );
my $hasinclude;
foreach my $l (@lines) {
	next if ($l =~ /^\s*\[\Q$target\E\]\s*$/);
	$hasinclude = 1 if ($l =~ /^include\s*=>\s*\Q$ctx\E/);
	push(@rebuilt, $l);
	}
push(@rebuilt, "include => $ctx") if (!$hasinclude);
push(@rebuilt, "exten => $exten,1,Goto($ctx,s,1)");
&write_context_block($file, $target, join("\n", @rebuilt));
&reload_dialplan_only();
return;
}
=head2 valid_id(name)

Returns 1 if the given name is valid for a PJSIP section ID.

=cut
sub valid_id
{
my ($id) = @_;
return $id =~ /^[A-Za-z0-9][A-Za-z0-9_\-.]{0,79}$/ ? 1 : 0;
}

=head2 valid_codecs(str)

Returns 1 if the string is a space or comma separated list of codec
names.

=cut
sub valid_codecs
{
my ($c) = @_;
return 0 if ($c eq '');
foreach my $x (split(/[\s,]+/, $c)) {
	return 0 if ($x !~ /^[A-Za-z0-9_\-!]+$/);
	}
return 1;
}

=head2 valid_int(value, [min], [max])

Returns 1 if the value is a valid integer in the optional range.

=cut
sub valid_int
{
my ($v, $min, $max) = @_;
return 0 if ($v eq '' || $v !~ /^[0-9]+$/);
return 0 if (defined($min) && $v < $min);
return 0 if (defined($max) && $v > $max);
return 1;
}

=head2 valid_host(host)

Returns 1 if the value looks like an IP address, host name or SIP URI.

=cut
sub valid_host
{
my ($h) = @_;
return $h =~ /^[A-Za-z0-9][A-Za-z0-9_\-.:]{0,254}$/ ? 1 : 0;
}

=head2 valid_ip_list(str)

Returns 1 if the string is a comma separated list of IP addresses or
networks.

=cut
sub valid_ip_list
{
my ($v) = @_;
return 0 if ($v eq '');
foreach my $x (split(/[\s,]+/, $v)) {
	return 0 if ($x !~ /^[0-9a-fA-F.:\/]+$/);
	}
return 1;
}

=head2 read_log_tail(path, lines)

Returns the last N lines of a log file, or undef if the file cannot be
read.

=cut
sub read_log_tail
{
my ($path, $lines) = @_;
return undef if (!-r $path);
$lines =~ s/[^0-9]//g;
$lines = 50 if ($lines eq '' || $lines < 1);
return &backquote_command("tail -n $lines ".&shell_quote($path).
			  " 2>/dev/null");
}

=head2 module_tabs()

Returns the list of tabs shown on the module main page, filtered by the
current user's ACL, as array refs of [ key, label, url, icon ].

=cut
sub module_tabs
{
my %acl = &get_module_acl();
my @tabs = (
	[ 'status', $text{'index_tab_status'}, 'status.cgi', 'status' ],
	[ 'endpoints', $text{'index_tab_endpoints'}, 'list_endpoints.cgi',
	  'endpoints' ],
	[ 'trunks', $text{'index_tab_trunks'}, 'list_trunks.cgi', 'trunks' ],
	[ 'conferences', $text{'index_tab_conferences'}, 'list_conferences.cgi',
	  'conferences' ],
	[ 'ivr', $text{'index_tab_ivr'}, 'ivr.cgi', 'ivr' ],
	[ 'queues', $text{'index_tab_queues'}, 'queues.cgi', 'queues' ],
	[ 'voicemail', $text{'index_tab_voicemail'}, 'voicemail.cgi',
	  'voicemail' ],
	[ 'dialplan', $text{'index_tab_dialplan'}, 'dialplan.cgi', 'dialplan' ],
	[ 'configs', $text{'index_tab_configs'}, 'list_configs.cgi', 'configs' ],
	[ 'console', $text{'index_tab_console'}, 'console.cgi', 'console' ],
	[ 'security', $text{'index_tab_security'}, 'security.cgi', 'security' ],
	[ 'recordings', $text{'index_tab_recordings'}, 'recordings.cgi',
	  'recordings' ],
	[ 'cdr', $text{'index_tab_cdr'}, 'cdr.cgi', 'cdr' ],
	[ 'logs', $text{'index_tab_logs'}, 'logs.cgi', 'logs' ],
	[ 'backup', $text{'index_tab_backup'}, 'backup.cgi', 'backup' ],
	[ 'firewall', $text{'index_tab_firewall'}, 'firewall.cgi', 'firewall' ],
	[ 'service', $text{'index_tab_service'}, 'service.cgi', 'service' ],
	);
my @rv;
foreach my $t (@tabs) {
	next if (!$acl{$t->[0]});
	push(@rv, $t);
	}
return @rv;
}

=head2 acl_can(acl-key)

Returns 1 if the current user is allowed the given module feature.

=cut
sub acl_can
{
my ($key) = @_;
my %acl = &get_module_acl();
return $acl{$key} ? 1 : 0;
}

=head2 cdrdb_detect()

Returns a hash describing the current CDR database deployment state.

=cut
sub cdrdb_detect
{
my $rv = { };
$rv->{'mysql_client'} = (-x '/usr/bin/mysql' || -x '/usr/bin/mariadb') ? 1 : 0;
$rv->{'mariadbd'} = (-x '/usr/sbin/mariadbd' || -x '/usr/sbin/mysqld') ? 1 : 0;
$rv->{'odbc_driver'} = -f '/usr/lib/x86_64-linux-gnu/odbc/libmaodbc.so' ? 1 : 0;
$rv->{'odbcinst'} = -f '/etc/odbcinst.ini' ? 1 : 0;
$rv->{'odbcini'} = -f '/etc/odbc.ini' ? 1 : 0;
if ($rv->{'odbcini'}) {
	my $lref = &read_file_lines('/etc/odbc.ini', 1);
	foreach my $l (@$lref) {
		if ($l =~ /^\[(\S+)\]/) { $rv->{'dsn'} = $1; last; }
		}
	}
if ($rv->{'mysql_client'}) {
	my $dbq = &backquote_command("mysql -N -B -e 'SHOW DATABASES' 2>/dev/null");
	if (!$?) {
		$rv->{'db_exists'} = ($dbq =~ /\basteriskcdrdb\b/) ? 1 : 0;
		}
	}
if ($rv->{'db_exists'}) {
	my $tq = &backquote_command(
		"mysql -N -B -e 'SHOW TABLES FROM asteriskcdrdb' 2>/dev/null");
	$rv->{'table_exists'} = ($tq =~ /\bcdr\b/) ? 1 : 0;
	if ($rv->{'table_exists'}) {
		my $cq = &backquote_command(
			"mysql -N -B -e 'SELECT COUNT(*) FROM asteriskcdrdb.cdr' 2>/dev/null");
		chomp($cq);
		$rv->{'rows'} = ($cq =~ /^\d+$/) ? $cq + 0 : 0;
		}
	}
if (&is_running()) {
	$rv->{'asterisk_up'} = 1;
	my $out = &run_cli('odbc show');
	if ($out =~ /asteriskcdrdb/) { $rv->{'odbc_class'} = 1; }
	if ($out =~ /Number of active connections:\s*(\d+)/) {
		$rv->{'odbc_connections'} = $1;
		}
	my $cdr = &run_cli('cdr show status');
	$rv->{'cdr_logging'} = ($cdr =~ /Logging:\s+Enabled/) ? 1 : 0;
	}
return $rv;
}

=head2 cdrdb_schema_sql()

Returns the CREATE TABLE statement for the cdr table.

=cut
sub cdrdb_schema_sql
{
return <<'EOT';
CREATE TABLE IF NOT EXISTS cdr (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  calldate DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  start DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  answer DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  end DATETIME NOT NULL DEFAULT '1970-01-01 00:00:00',
  clid VARCHAR(80) NOT NULL DEFAULT '',
  src VARCHAR(80) NOT NULL DEFAULT '',
  dst VARCHAR(80) NOT NULL DEFAULT '',
  dcontext VARCHAR(80) NOT NULL DEFAULT '',
  channel VARCHAR(80) NOT NULL DEFAULT '',
  dstchannel VARCHAR(80) NOT NULL DEFAULT '',
  lastapp VARCHAR(80) NOT NULL DEFAULT '',
  lastdata VARCHAR(80) NOT NULL DEFAULT '',
  duration INT NOT NULL DEFAULT 0,
  billsec INT NOT NULL DEFAULT 0,
  disposition VARCHAR(45) NOT NULL DEFAULT '',
  amaflags INT NOT NULL DEFAULT 0,
  accountcode VARCHAR(20) NOT NULL DEFAULT '',
  uniqueid VARCHAR(150) NOT NULL DEFAULT '',
  userfield VARCHAR(255) NOT NULL DEFAULT '',
  did VARCHAR(50) NOT NULL DEFAULT '',
  recordingfile VARCHAR(255) NOT NULL DEFAULT '',
  PRIMARY KEY (id),
  KEY calldate (calldate), KEY dst (dst), KEY uniqueid (uniqueid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
EOT
}

=head2 cdrdb_trigger_sql()

Returns the trigger SQL that fills start/answer/end from calldate.

=cut
sub cdrdb_trigger_sql
{
return <<'EOT';
DELIMITER //
CREATE TRIGGER cdr_fill_dates BEFORE INSERT ON cdr
FOR EACH ROW
BEGIN
  IF NEW.start = '1970-01-01 00:00:00' THEN SET NEW.start = NEW.calldate; END IF;
  IF NEW.answer = '1970-01-01 00:00:00' THEN SET NEW.answer = NEW.calldate; END IF;
  IF NEW.end = '1970-01-01 00:00:00' THEN SET NEW.end = NEW.calldate; END IF;
END
//
DELIMITER ;
EOT
}

=head2 cdrdb_deploy(dbpass, moduser, modpass)

Deploys the full CDR database stack. Returns (ok, error).

=cut
sub cdrdb_deploy
{
my ($dbpass, $moduser, $modpass) = @_;
$moduser ||= 'webmincdr';
my $out = &backquote_command(
	"DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ".
	"mariadb-server mariadb-client unixodbc odbc-mariadb 2>&1");
return (0, "apt-get install failed: $out") if ($?);
&system_logged("systemctl enable --now mariadb >/dev/null 2>&1");
sleep(2);
my $st = &backquote_command("systemctl is-active mariadb 2>/dev/null");
return (0, "mariadb service not active") if ($st !~ /active/);
my $rc = &backquote_command(
	"mysql -e ".&shell_quote(
	"CREATE DATABASE IF NOT EXISTS asteriskcdrdb ".
	"CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci")." 2>&1");
return (0, "create database failed: $rc") if ($?);
&write_file_contents('/tmp/.am_cdr_schema.sql', &cdrdb_schema_sql());
&backquote_command("mysql asteriskcdrdb < /tmp/.am_cdr_schema.sql 2>&1");
return (0, "create table failed") if ($?);
unlink('/tmp/.am_cdr_schema.sql');
my $trig = &backquote_command("mysql -N -B -e 'SHOW TRIGGERS FROM asteriskcdrdb' 2>/dev/null");
if ($trig !~ /cdr_fill_dates/) {
	&write_file_contents('/tmp/.am_cdr_trigger.sql', &cdrdb_trigger_sql());
	&backquote_command("mysql asteriskcdrdb < /tmp/.am_cdr_trigger.sql 2>&1");
	unlink('/tmp/.am_cdr_trigger.sql');
	}
my $drv = '/usr/lib/x86_64-linux-gnu/odbc/libmaodbc.so';
return (0, "ODBC driver libmaodbc.so not found") if (!-f $drv);
&write_file_contents('/etc/odbcinst.ini',
	"[MariaDB]\nDriver = $drv\nUsageCount = 1\n");
&write_file_contents('/etc/odbc.ini',
	"[asteriskcdrdb]\nDriver = MariaDB\nServer = localhost\n".
	"Database = asteriskcdrdb\nSocket = /var/run/mysqld/mysqld.sock\n".
	"Option = 3\n");
&write_file_contents('/etc/asterisk/res_odbc.conf',
	"[asteriskcdrdb]\nenabled => yes\ndsn => asteriskcdrdb\n".
	"username => astcdr\npassword => $dbpass\n".
	"pre-connect => yes\n");
&write_file_contents('/etc/asterisk/cdr_odbc.conf',
	"[global]\ndsn => asteriskcdrdb\nloguniqueid => yes\n".
	"dispositionstring => yes\ntable => cdr\nhrtime => yes\n");
my $uq = &backquote_command("mysql -e ".&shell_quote(
	"CREATE USER IF NOT EXISTS '".$moduser."'@'localhost' ".
	"IDENTIFIED BY '".$modpass."'")." 2>&1");
if ($?) {
	$uq = &backquote_command("mysql -e ".&shell_quote(
		"ALTER USER '".$moduser."'@'localhost' IDENTIFIED BY '".$modpass."'").
		" 2>&1");
	return (0, "create user failed: $uq") if ($?);
	}
&backquote_command("mysql -e ".&shell_quote(
	"GRANT SELECT ON asteriskcdrdb.* TO '".$moduser."'@'localhost'; ".
	"FLUSH PRIVILEGES")." 2>&1");
$config{'cdr_source'} = 'mysql';
$config{'cdr_mysql_cmd'} = 'mysql';
$config{'cdr_mysql_db'} = 'asteriskcdrdb';
$config{'cdr_mysql_user'} = $moduser;
$config{'cdr_mysql_pass'} = $modpass;
&save_module_config();
&do_service('restart');
return (1, undef);
}

=head2 save_endpoint_batch(data)

Creates multiple internal endpoints at once. Input keys: start (first
number), count, context, codecs, password (optional - auto-generated
when empty), callerid_prefix, dtmf, max_contacts, qualify, transport,
rtp_symmetric, force_rport, rewrite_contact, direct_media,
media_encryption, ice_support.
Returns (ok, list-ref of {id, password} created) or (0, error).

=cut
sub save_endpoint_batch
{
my ($d) = @_;
my $start = $d->{'start'};
my $count = int($d->{'count'} || 0);
return (0, undef, "bad start") if (!&valid_id($start) && $start !~ /^\d+$/);
return (0, undef, "bad count") if ($count < 1 || $count > 100);
my @created;
my $num = $start;
for (my $i = 0; $i < $count; $i++) {
	my $pw = $d->{'password'};
	if ($pw eq '') {
		# авто-пароль: читаемая база + суффикс номера
		my @chars = ('a'..'k', 'm'..'n', 'p'..'z', '2'..'9');
		$pw = join('', map { $chars[int(rand(scalar @chars))] } 1..10);
		$pw .= $num;
		}
	my $cid = $d->{'callerid_prefix'} ne '' ?
		  $d->{'callerid_prefix'}." <".$num.">" : $num;
	my $ed = { 'id' => $num, 'create' => 1,
		   'context' => $d->{'context'},
		   'callerid' => $cid,
		   'codecs' => $d->{'codecs'},
		   'transport' => $d->{'transport'},
		   'dtmf' => $d->{'dtmf'},
		   'username' => $num,
		   'password' => $pw,
		   'max_contacts' => $d->{'max_contacts'},
		   'qualify' => $d->{'qualify'},
		   'rtp_symmetric' => $d->{'rtp_symmetric'},
		   'force_rport' => $d->{'force_rport'},
		   'rewrite_contact' => $d->{'rewrite_contact'},
		   'direct_media' => $d->{'direct_media'},
		   'media_encryption' => $d->{'media_encryption'},
		   'ice_support' => 'no',
		   };
	&save_endpoint($ed);
	push(@created, { 'id' => $num, 'password' => $pw });
	$num++;
}
return (1, \@created, undef);
}

1;

=head2 confbridge_participants(name)

Returns a list of hashes describing participants in an active ConfBridge
conference. Parses `confbridge list <name>` output.

=cut
sub confbridge_participants
{
my ($name) = @_;
my $out = &run_cli("confbridge list ".&shell_quote($name));
my @rv;
foreach my $line (split(/\n/, $out)) {
	my $s = $line;
	$s =~ s/\s+$//;
	next if (!$s);
	next if ($s =~ /^(Channel|===)/);
	next if ($s =~ /No conference/);
	my @parts = split(/\s+/, $s);
	next if (scalar(@parts) < 5);
	my $channel = $parts[0];
	my $rest = $parts[1];
	my @tail = @parts[1..$#parts];
	my $flags = "";
	if (@tail && length($tail[0]) <= 3 && $tail[0] =~ /^[m!sU]+$/) {
		$flags = shift(@tail);
		}
	next if (scalar(@tail) < 4);
	my ($profile, $bridge, $menu) = ($tail[0], $tail[1], $tail[2]);
	my $callerid = join(" ", @tail[3..$#tail]);
	my $type = $channel;
	$type = "PJSIP" if ($channel =~ /^PJSIP/);
	$type = "Local" if ($channel =~ /^Local/);
	$type = "SIP" if ($channel =~ /^SIP/);
	my $number = (split(/\s+/, $callerid))[0] || "";
	if (!$number || $number =~ /^</) {
		if ($channel =~ /^(?:PJSIP|SIP)\/([^-;]+)/) { $number = $1; }
		}
	push(@rv, { 'channel' => $channel, 'flags' => $flags,
		    'muted' => ($flags =~ /m/ ? 1 : 0),
		    'admin' => ($flags =~ /!/ ? 1 : 0),
		    'profile' => $profile, 'bridge' => $bridge,
		    'menu' => $menu, 'callerid' => $callerid,
		    'number' => $number, 'type' => $type });
	}
return @rv;
}

=head2 confbridge_is_active(name)

Returns a hash with bridge info (users/locked/muted) if the bridge exists,
or undef otherwise.

=cut
sub confbridge_is_active
{
my ($name) = @_;
my $out = &run_cli("confbridge list ".&shell_quote($name));
return undef if ($out =~ /No conference/);
my $info = { 'locked' => 0, 'muted' => 0, 'users' => 0 };
foreach my $line (split(/\n/, $out)) {
	if ($line =~ /^\s*$name\s+(\d+)\s+\d+\s+(Yes|No)\s+(Yes|No)/i) {
		$info->{'users'} = $1;
		$info->{'locked'} = ($2 =~ /Yes/i) ? 1 : 0;
		$info->{'muted'} = ($3 =~ /Yes/i) ? 1 : 0;
		return $info;
		}
	}
return undef;
}

=head2 confbridge_mute(name, channel)

Mute a participant.

=cut
sub confbridge_mute
{
my ($name, $channel) = @_;
return &run_cli("confbridge mute ".&shell_quote($name)." ".
		&shell_quote($channel));
}

=head2 confbridge_unmute(name, channel)

Unmute a participant.

=cut
sub confbridge_unmute
{
my ($name, $channel) = @_;
return &run_cli("confbridge unmute ".&shell_quote($name)." ".
		&shell_quote($channel));
}

=head2 confbridge_kick(name, channel)

Kick a participant.

=cut
sub confbridge_kick
{
my ($name, $channel) = @_;
return &run_cli("confbridge kick ".&shell_quote($name)." ".
		&shell_quote($channel));
}

=head2 confbridge_lock(name, on)

Lock (on=1) or unlock (on=0) a bridge.

=cut
sub confbridge_lock
{
my ($name, $on) = @_;
return &run_cli("confbridge ".($on ? "lock" : "unlock").
		" ".&shell_quote($name));
}

=head2 confbridge_invite(name, number)

Invite a PJSIP endpoint number into a conference by originating a call.

=cut
sub confbridge_invite
{
my ($name, $number) = @_;
my $ctx = "asterisk_manager-conf-invite";
# ensure context exists
my $dialplan = &read_file_contents("/etc/asterisk/extensions.conf");
if ($dialplan !~ /\[$ctx\]/) {
	&write_context_block("/etc/asterisk/extensions.conf", $ctx,
		"exten => _X!,1,Dial(PJSIP/\${EXTEN},30)\n same => n,ConfBridge()\n");
	&run_cli("core reload");
	}
return &run_cli("channel originate Local/".$number."\@".$ctx.
		" application ConfBridge ".&shell_quote($name.",".$name.",".
		$name."_user,".$name."_menu"));
}

=head2 confbridge_invite_group(name, members)

Invite multiple numbers. Returns a hashref keyed by number with results.

=cut
sub confbridge_invite_group
{
my ($name, $members) = @_;
my %rv;
foreach my $n (@$members) {
	next if (!$n || $n !~ /^\S+$/);
	$rv{$n} = &confbridge_invite($name, $n);
	}
return \%rv;
}

=head2 groups_file()

Path of the JSON file storing abonent groups.

=cut
sub groups_file
{
return "/etc/asterisk/asterisk_manager_groups.json";
}

=head2 groups_list()

Returns a list of hashes { name, members[] }.

=cut
sub groups_list
{
my $f = &groups_file();
return () if (!-f $f);
my $txt = &read_file_contents($f);
return () if (!$txt);
my $json = &json_decode($txt);
my @rv;
foreach my $k (sort keys %$json) {
	push(@rv, { 'name' => $k, 'members' => $json->{$k} });
	}
return @rv;
}

=head2 groups_get_members(name)

Returns array ref of members for one group.

=cut
sub groups_get_members
{
my ($name) = @_;
my $f = &groups_file();
return [] if (!-f $f);
my $json = &json_decode(&read_file_contents($f));
return $json->{$name} || [];
}

=head2 groups_save(name, members)

Creates or updates a group. Returns 1 on success.

=cut
sub groups_save
{
my ($name, $members) = @_;
my $f = &groups_file();
my $json = {};
if (-f $f) {
	eval { $json = &json_decode(&read_file_contents($f)); };
	}
$json->{$name} = $members;
&write_file_contents($f, &json_encode($json));
return 1;
}

=head2 groups_delete(name)

Deletes a group. Returns 1 if existed.

=cut
sub groups_delete
{
my ($name) = @_;
my $f = &groups_file();
return 0 if (!-f $f);
my $json = &json_decode(&read_file_contents($f));
if (!exists($json->{$name})) { return 0; }
delete $json->{$name};
&write_file_contents($f, &json_encode($json));
return 1;
}

=head2 conference_journal(conf, limit)

Reads the conference journal (last N entries), optionally filtered by conf name.

=cut
sub conference_journal
{
my ($conf, $limit) = @_;
my $f = "/etc/asterisk/conference_journal.json";
return () if (!-f $f);
my $json = &json_decode(&read_file_contents($f));
my @rv = @$json;
if ($conf) {
	@rv = grep { $_->{'conf'} eq $conf } @rv;
	}
@rv = @rv[-$limit..-1] if ($limit && scalar(@rv) > $limit);
return @rv;
}

=head2 conference_journal_append(conf, number, event)

Append an event to the journal.

=cut
sub conference_journal_append
{
my ($conf, $number, $event) = @_;
my $f = "/etc/asterisk/conference_journal.json";
my @data;
if (-f $f) {
	eval { @data = @{&json_decode(&read_file_contents($f))}; };
	}
my $now = POSIX::strftime("%Y-%m-%d %H:%M:%S", localtime());
push(@data, { 'ts' => $now, 'conf' => $conf,
	      'number' => $number, 'event' => $event });
@data = @data[-5000..-1] if (scalar(@data) > 5000);
&write_file_contents($f, &json_encode(\@data));
return 1;
}
